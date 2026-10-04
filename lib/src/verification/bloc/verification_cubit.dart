// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/linked/linked_xmpp_account_service.dart';
import 'package:axichat/src/xmpp/omemo/legacy_omemo.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'verification_cubit.freezed.dart';
part 'verification_state.dart';

class VerificationCubit extends Cubit<VerificationState> {
  VerificationCubit({
    required this.chat,
    required OmemoService omemoService,
    LinkedXmppAccountService? linkedXmppAccountService,
  }) : _linkedXmppAccountService = linkedXmppAccountService,
       _omemoService = omemoService,
       super(const VerificationState(loading: true)) {
    _initialize();
  }

  final Chat chat;
  final OmemoService _omemoService;
  final LinkedXmppAccountService? _linkedXmppAccountService;

  ({String accountJid, String peerJid, bool linked}) get _chatIdentity {
    final principalJid = normalizedBareAddressValue(_omemoService.myJid);
    final accountJid = normalizedBareAddressValue(chat.accountJid);
    final peerJid = normalizedBareAddressValue(chat.peerJid);
    if (principalJid == null ||
        accountJid == null ||
        peerJid == null ||
        chat.accountJid != accountJid ||
        chat.peerJid != peerJid ||
        chat.type != ChatType.chat ||
        !chat.defaultTransport.isXmpp) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
    return (
      accountJid: accountJid,
      peerJid: peerJid,
      linked: accountJid != principalJid,
    );
  }

  Future<void> _initialize() async {
    try {
      final identity = _chatIdentity;
      if (identity.linked) {
        final linkedService = _linkedXmppAccountService;
        if (linkedService == null) {
          throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
        }
        await linkedService.populateTrustCacheForChat(chat);
      } else {
        await _omemoService.populateTrustCache(jid: identity.peerJid);
      }
      await _loadFingerprints();
    } on LegacyOmemoException catch (error) {
      emit(state.copyWith(error: error.failure));
    } finally {
      _clearLoadingIfNeeded();
    }
  }

  Future<void> loadFingerprints() async {
    if (state.loading) return;
    emit(state.copyWith(loading: true, error: null));
    try {
      await _loadFingerprints();
    } on LegacyOmemoException catch (error) {
      emit(state.copyWith(error: error.failure));
    } finally {
      _clearLoadingIfNeeded();
    }
  }

  Future<void> _loadFingerprints() async {
    final identity = _chatIdentity;
    late final List<OmemoFingerprint> fingerprints;
    late final List<OmemoFingerprint> myFingerprints;
    late final OmemoFingerprint? currentFingerprint;
    if (identity.linked) {
      final linkedService = _linkedXmppAccountService;
      if (linkedService == null) {
        throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
      }
      final result = await linkedService.fingerprintsForChat(chat);
      fingerprints = result.peerFingerprints;
      myFingerprints = result.ownFingerprints;
      currentFingerprint = result.currentFingerprint;
    } else {
      fingerprints = await _omemoService.getFingerprints(jid: identity.peerJid);
      myFingerprints = await _omemoService.getFingerprints(
        jid: identity.accountJid,
      );
      currentFingerprint = await _omemoService.getCurrentFingerprint();
    }
    emit(
      state.copyWith(
        fingerprints: fingerprints,
        myFingerprints: myFingerprints,
        currentFingerprint: currentFingerprint,
      ),
    );
  }

  Future<void> setDeviceTrust({
    required OmemoFingerprint fingerprint,
    required BTBVTrustState trust,
  }) async {
    if (state.loading) return;
    emit(state.copyWith(loading: true, error: null));
    try {
      final identity = _chatIdentity;
      if (identity.linked) {
        final linkedService = _linkedXmppAccountService;
        if (linkedService == null) {
          throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
        }
        await linkedService.setDeviceTrustForChat(
          chat: chat,
          fingerprint: fingerprint,
          trust: trust,
        );
      } else {
        _requireFingerprintInChat(fingerprint, identity);
        await _omemoService.setDeviceTrust(
          jid: fingerprint.jid,
          device: fingerprint.deviceID,
          expectedFingerprint: fingerprint.fingerprint,
          trust: trust,
        );
      }
      await _loadFingerprints();
    } on LegacyOmemoException catch (error) {
      await _recoverVerificationFailure(error);
    } finally {
      _clearLoadingIfNeeded();
    }
  }

  Future<void> labelFingerprint({
    required OmemoFingerprint fingerprint,
    required String label,
  }) async {
    if (state.loading) return;
    emit(state.copyWith(loading: true, error: null));
    try {
      final identity = _chatIdentity;
      if (identity.linked) {
        final linkedService = _linkedXmppAccountService;
        if (linkedService == null) {
          throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
        }
        await linkedService.labelFingerprintForChat(
          chat: chat,
          fingerprint: fingerprint,
          label: label,
        );
      } else {
        _requireFingerprintInChat(fingerprint, identity);
        await _omemoService.labelFingerprint(
          jid: fingerprint.jid,
          device: fingerprint.deviceID,
          expectedFingerprint: fingerprint.fingerprint,
          label: label,
        );
      }
      await _loadFingerprints();
    } on LegacyOmemoException catch (error) {
      await _recoverVerificationFailure(error);
    } finally {
      _clearLoadingIfNeeded();
    }
  }

  Future<void> regenerateDevice() async {
    if (state.loading) return;
    emit(state.copyWith(loading: true, error: null));
    try {
      final identity = _chatIdentity;
      if (identity.linked) {
        final linkedService = _linkedXmppAccountService;
        if (linkedService == null) {
          throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
        }
        await linkedService.regenerateDeviceForChat(chat);
      } else {
        await _omemoService.regenerateDevice();
      }
      await _loadFingerprints();
    } on LegacyOmemoException catch (error) {
      emit(state.copyWith(error: error.failure));
    } finally {
      _clearLoadingIfNeeded();
    }
  }

  Future<void> _recoverVerificationFailure(LegacyOmemoException error) async {
    emit(state.copyWith(error: error.failure));
    if (error.failure != LegacyOmemoFailure.staleFingerprint) return;
    try {
      await _loadFingerprints();
    } on LegacyOmemoException catch (refreshError) {
      emit(state.copyWith(error: refreshError.failure));
    }
  }

  void _requireFingerprintInChat(
    OmemoFingerprint fingerprint,
    ({String accountJid, String peerJid, bool linked}) identity,
  ) {
    final fingerprintJid = normalizedBareAddressValue(fingerprint.jid);
    if (fingerprintJid != identity.accountJid &&
        fingerprintJid != identity.peerJid) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidAccount);
    }
  }

  void _clearLoadingIfNeeded() {
    if (state.loading) {
      emit(state.copyWith(loading: false));
    }
  }
}
