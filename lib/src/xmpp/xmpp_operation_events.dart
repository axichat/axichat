// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;

enum XmppOperationKind {
  pubSubBookmarks,
  pubSubConversations,
  pubSubDrafts,
  draftSave,
  pubSubSpam,
  pubSubAddressBlock,
  pubSubCalendarSnapshot,
  pubSubAvatarMetadata,
  pubSubFetch,
  mamGlobalSync,
  mamMucSync,
  mamFetch,
  mucCreate,
  mucJoin,
  selfAvatarPublish,
  omemoInitialization,
  omemoDeviceMaintenance,
  omemoDeviceRefresh,
  omemoSession,
  omemoPreKeyRotation;

  bool get canStartWhileDisconnected => this == XmppOperationKind.draftSave;
}

final class XmppOmemoActivityEvent extends mox.OmemoActivityEvent {
  XmppOmemoActivityEvent({
    required this.operationToken,
    required super.operation,
    required super.stage,
    super.jid,
    super.deviceId,
    super.error,
    this.cancelled = false,
    this.retryable = false,
  });

  final Object operationToken;
  final bool cancelled;
  final bool retryable;
}

extension OmemoActivityEventXmppOperation on mox.OmemoActivityEvent {
  XmppOperationEvent? toXmppOperationEvent({required String accountJid}) {
    if (operation == mox.OmemoActivityOperation.persistRatchets &&
        deviceId == null) {
      return null;
    }
    final bareAccountJid = validatedBareAddress(accountJid);
    if (bareAccountJid == null) {
      throw ArgumentError.value(accountJid, 'accountJid');
    }
    final XmppOperationKind kind = switch (operation) {
      mox.OmemoActivityOperation.initializeRuntime =>
        XmppOperationKind.omemoInitialization,
      mox.OmemoActivityOperation.generateDevice ||
      mox.OmemoActivityOperation.publishDeviceBundle ||
      mox.OmemoActivityOperation.regenerateDevice =>
        XmppOperationKind.omemoDeviceMaintenance,
      mox.OmemoActivityOperation.fetchDeviceList ||
      mox.OmemoActivityOperation.fetchBundlesBatch ||
      mox.OmemoActivityOperation.retrieveAllBundles =>
        XmppOperationKind.omemoDeviceRefresh,
      mox.OmemoActivityOperation.fetchDeviceBundle ||
      mox.OmemoActivityOperation.persistRatchets ||
      mox.OmemoActivityOperation.removeRatchets ||
      mox.OmemoActivityOperation.resetAllSessions ||
      mox.OmemoActivityOperation.resetSession ||
      mox.OmemoActivityOperation.sendEmptyMessage =>
        XmppOperationKind.omemoSession,
      mox.OmemoActivityOperation.rotatePreKeys =>
        XmppOperationKind.omemoPreKeyRotation,
    };
    final activity = this;
    return XmppOperationEvent(
      kind: kind,
      stage: switch (activity) {
        XmppOmemoActivityEvent(cancelled: true) => XmppOperationStage.cancel,
        _ => switch (stage) {
          mox.OmemoActivityStage.start => XmppOperationStage.start,
          mox.OmemoActivityStage.end => XmppOperationStage.end,
        },
      },
      isSuccess: error == null,
      accountJid: bareAccountJid,
      operationToken: activity is XmppOmemoActivityEvent
          ? activity.operationToken
          : null,
      retryable: activity is XmppOmemoActivityEvent && activity.retryable,
      error: error,
      trackingTarget: kind == XmppOperationKind.omemoSession
          ? (jid: normalizedAddressKey(jid), deviceId: deviceId)
          : null,
    );
  }
}

enum XmppOperationStage { start, end, cancel }

extension XmppOperationStageState on XmppOperationStage {
  bool get isStart => this == XmppOperationStage.start;
  bool get isEnd => this == XmppOperationStage.end;
  bool get isCancel => this == XmppOperationStage.cancel;
}

final class XmppOperationEvent extends mox.XmppEvent {
  XmppOperationEvent({
    required this.kind,
    required this.stage,
    this.isSuccess = true,
    this.accountJid,
    this.operationToken,
    this.trackingTarget,
    this.retryable = false,
    this.error,
  });

  final XmppOperationKind kind;
  final XmppOperationStage stage;
  final bool isSuccess;
  final String? accountJid;
  final Object? operationToken;
  final ({String? jid, int? deviceId})? trackingTarget;
  final bool retryable;
  final Object? error;
}
