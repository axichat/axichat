// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/localization/app_localizations.dart';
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

final class XmppPubSubOperation {
  XmppPubSubOperation(this.node, this.kind);
  final String node;
  final XmppOperationKind kind;

  String failureMessage(AppLocalizations l10n) {
    final feature = switch (node) {
      'urn:axi:settings' => l10n.settingsButtonLabel,
      'urn:axi:chat-settings' => l10n.chatSettings,
      'urn:axi:contacts' => l10n.homeTabContacts,
      'urn:axi:reminders' => l10n.calendarRemindersTitle,
      'urn:axi:meeting_attendance' => l10n.homeRailCalendar,
      'urn:xmpp:mds:displayed:0' => l10n.chatCapabilityReadReceipts,
      'urn:axi:recipient-folder-rules' ||
      'urn:axi:message-collections' => l10n.homeTabFolders,
      _ => null,
    };
    if (feature != null) return '$feature · ${l10n.chatsRefreshFailed}';
    return switch (kind) {
      XmppOperationKind.pubSubBookmarks =>
        l10n.xmppOperationPubSubBookmarksFailure,
      XmppOperationKind.pubSubDrafts => l10n.xmppOperationPubSubDraftsFailure,
      XmppOperationKind.pubSubCalendarSnapshot =>
        l10n.xmppOperationPubSubCalendarSnapshotFailure,
      XmppOperationKind.pubSubConversations =>
        l10n.xmppOperationPubSubConversationsFailure,
      XmppOperationKind.pubSubAvatarMetadata =>
        l10n.xmppOperationPubSubAvatarMetadataFailure,
      XmppOperationKind.pubSubAddressBlock =>
        l10n.xmppOperationPubSubEmailBlocklistFailure,
      XmppOperationKind.pubSubSpam => l10n.xmppOperationPubSubSpamFailure,
      XmppOperationKind.mamGlobalSync => l10n.historySyncFailed,
      _ => l10n.xmppOperationPubSubFetchFailure,
    };
  }

  Future<T> run<T>({
    required bool visible,
    required void Function(XmppOperationEvent) emit,
    required Future<T> Function() action,
    required bool Function(T) succeeded,
  }) async {
    if (!visible) return action();
    final report = XmppManualRefreshReport.current;
    report?._pending.add(this);
    void send(XmppOperationStage stage, bool success) => emit(
      XmppOperationEvent(
        kind: kind,
        stage: stage,
        operationToken: this,
        isSuccess: success,
        error: success ? null : this,
      ),
    );
    if (report == null) send(XmppOperationStage.start, true);
    var success = false;
    try {
      final result = await action();
      success = succeeded(result);
      return result;
    } finally {
      if (report == null) {
        send(XmppOperationStage.end, success);
      } else if (report._pending.remove(this) && !success) {
        if (report.active) {
          report.failures[node] = this;
        } else {
          send(XmppOperationStage.start, true);
          send(XmppOperationStage.end, false);
        }
      }
    }
  }
}

enum XmppRefreshStage {
  connection,
  blocklist,
  history;

  String failureMessage(AppLocalizations l10n) => switch (this) {
    connection => l10n.linkedXmppStatusConnectionFailed,
    blocklist => '${l10n.profileBlocklistTitle} · ${l10n.chatsRefreshFailed}',
    history => l10n.historySyncFailed,
  };
}

final class XmppManualRefreshReport {
  XmppRefreshStage? stage;

  static XmppManualRefreshReport? get current {
    final report =
        Zone.current[XmppManualRefreshReport] as XmppManualRefreshReport?;
    return report != null && report.active ? report : null;
  }

  static bool failed(XmppRefreshStage stage) {
    current?.stage = stage;
    return false;
  }

  final failedLinkedAccounts = <String>[];
  final failures = <String, XmppPubSubOperation>{};
  final _pending = <XmppPubSubOperation>{};

  void recordTimedOutOperations() {
    for (final operation in _pending) {
      failures[operation.node] = operation;
    }
    _pending.clear();
  }

  bool active = false;

  Future<T> run<T>(Future<T> Function() action) async {
    active = true;
    try {
      return await runZoned(
        action,
        zoneValues: {XmppManualRefreshReport: this},
      );
    } finally {
      active = false;
    }
  }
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
