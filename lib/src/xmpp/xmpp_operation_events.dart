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
  omemoSessionRepair,
  omemoPreKeyRotation;

  bool get canStartWhileDisconnected => this == XmppOperationKind.draftSave;
}

extension OmemoActivityEventXmppOperation on mox.OmemoActivityEvent {
  XmppOperationEvent? toXmppOperationEvent({String? accountJid}) {
    if (operation == mox.OmemoActivityOperation.persistRatchets &&
        deviceId == null) {
      return null;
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
      mox.OmemoActivityOperation.sendEmptyMessage =>
        XmppOperationKind.omemoSession,
      mox.OmemoActivityOperation.resetSession =>
        XmppOperationKind.omemoSessionRepair,
      mox.OmemoActivityOperation.rotatePreKeys =>
        XmppOperationKind.omemoPreKeyRotation,
    };
    return XmppOperationEvent(
      kind: kind,
      stage: switch (stage) {
        mox.OmemoActivityStage.start => XmppOperationStage.start,
        mox.OmemoActivityStage.end => XmppOperationStage.end,
      },
      isSuccess: error == null,
      accountJid: normalizedBareAddressValue(accountJid),
      trackingTarget:
          kind == XmppOperationKind.omemoSession ||
              kind == XmppOperationKind.omemoSessionRepair
          ? (jid: normalizedAddressKey(jid) ?? jid, deviceId: deviceId)
          : null,
    );
  }
}

enum XmppOperationStage { start, end }

extension XmppOperationStageState on XmppOperationStage {
  bool get isStart => this == XmppOperationStage.start;
  bool get isEnd => this == XmppOperationStage.end;
}

final class XmppOperationEvent extends mox.XmppEvent {
  XmppOperationEvent({
    required this.kind,
    required this.stage,
    this.isSuccess = true,
    this.accountJid,
    this.trackingTarget,
  });

  final XmppOperationKind kind;
  final XmppOperationStage stage;
  final bool isSuccess;
  final String? accountJid;
  final ({String? jid, int? deviceId})? trackingTarget;
}
