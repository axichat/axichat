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
  XmppPubSubOperation(this.node, this.kind) : _waitTimedOut = false;
  XmppPubSubOperation._waitTimeout(this.node, this.kind) : _waitTimedOut = true;
  XmppPubSubOperation.globalHistory()
    : this(mox.mamXmlns, XmppOperationKind.mamGlobalSync);

  final String node;
  final XmppOperationKind kind;
  final bool _waitTimedOut;
  bool _waitDeadlineReached = false;
  bool? _succeeded;
  XmppOperationStage? _emittedStage;

  XmppPubSubOperation get waitTimeout {
    _waitDeadlineReached = true;
    return XmppPubSubOperation._waitTimeout(node, kind);
  }

  XmppPubSubOperation get waitFailure =>
      _succeeded == false ? this : waitTimeout;

  String failureMessage(AppLocalizations l10n) {
    final feature = switch (node) {
      mox.mamXmlns when _waitTimedOut => l10n.chatCapabilityMessageHistory,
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
    if (feature != null) {
      return '$feature · ${_waitTimedOut ? l10n.messageErrorServerTimeout : l10n.chatsRefreshFailed}';
    }
    final message = switch (kind) {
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
    return _waitTimedOut
        ? '$message · ${l10n.messageErrorServerTimeout}'
        : message;
  }

  static Future<T> observe<T>(
    Set<XmppPubSubOperation> operations,
    Future<T> Function() action,
  ) => runZoned(action, zoneValues: {XmppPubSubOperation: operations});

  void _send(
    void Function(XmppOperationEvent) emit,
    XmppOperationStage stage,
    bool success,
  ) {
    if (_emittedStage?.isEnd == true || _emittedStage == stage) return;
    _emittedStage = stage;
    if (stage.isEnd) _succeeded = success;
    emit(
      XmppOperationEvent(
        kind: kind,
        stage: stage,
        operationToken: this,
        manualRefresh: XmppManualRefreshReport.current != null,
        isSuccess: success,
        error: success ? null : this,
      ),
    );
  }

  void start(void Function(XmppOperationEvent) emit) =>
      _send(emit, XmppOperationStage.start, true);

  void finish(void Function(XmppOperationEvent) emit, {required bool success}) {
    if (!success && _waitDeadlineReached) {
      _cancelProgress(emit);
      return;
    }
    if (!success && XmppManualRefreshReport.current != null) {
      _emitFailure(emit);
    } else {
      _send(emit, XmppOperationStage.end, success);
    }
  }

  void _cancelProgress(void Function(XmppOperationEvent) emit) {
    if (_emittedStage == XmppOperationStage.start) {
      _send(emit, XmppOperationStage.cancel, true);
    }
  }

  void _emitFailure(
    void Function(XmppOperationEvent) emit, {
    bool unsolicited = false,
  }) {
    if (unsolicited && _waitDeadlineReached) {
      _cancelProgress(emit);
      return;
    }
    _send(emit, XmppOperationStage.failed, false);
  }

  Future<T> run<T>({
    required bool visible,
    required void Function(XmppOperationEvent) emit,
    required Future<T> Function() action,
    required bool Function(T) succeeded,
  }) async {
    if (!visible) return action();
    final report = XmppManualRefreshReport.current;
    final observed =
        Zone.current[XmppPubSubOperation] as Set<XmppPubSubOperation>?;
    observed?.add(this);
    report?._pending.add(this);
    if (report == null ||
        (report.isSessionCurrent() && !report.failures.containsKey(node))) {
      start(emit);
    }
    var success = false;
    try {
      final result = await action();
      success = succeeded(result);
      return result;
    } finally {
      _succeeded = success;
      if (success) observed?.remove(this);
      report?._pending.remove(this);
      if (report == null) {
        finish(emit, success: success);
      } else if (report.isSessionCurrent()) {
        if (success) {
          if (_emittedStage == XmppOperationStage.start) {
            finish(emit, success: true);
          }
        } else if (identical(
          report.failures.putIfAbsent(node, () => this),
          this,
        )) {
          _emitFailure(emit, unsolicited: true);
        } else {
          _cancelProgress(emit);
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
  XmppManualRefreshReport({this.isSessionCurrent = _alwaysCurrent});
  static bool _alwaysCurrent() => true;
  final bool Function() isSessionCurrent;
  XmppRefreshStage? stage;
  bool hasUnattributedFailure = false;
  bool get ownsXmppFailure =>
      failures.isNotEmpty && stage == null && !hasUnattributedFailure;
  XmppPubSubOperation? historyOperation;

  static XmppManualRefreshReport? get current {
    final report =
        Zone.current[XmppManualRefreshReport] as XmppManualRefreshReport?;
    return report != null && report.active ? report : null;
  }

  static bool failed(XmppRefreshStage stage) {
    final report = current;
    if (stage == XmppRefreshStage.history) {
      if (report != null) {
        final operation =
            report.historyOperation ?? XmppPubSubOperation.globalHistory();
        report.failures[operation.node] = operation;
      }
    } else {
      report?.stage = stage;
    }
    return false;
  }

  final failedLinkedAccounts = <String>[];
  final failures = <String, XmppPubSubOperation>{};
  final _pending = <XmppPubSubOperation>{};

  void recordTimedOutOperations({XmppManualRefreshReport? source}) {
    for (final operation in (source ?? this)._pending) {
      failures.putIfAbsent(operation.node, () => operation.waitFailure);
    }
  }

  bool active = false;

  Future<T> run<T>(
    Future<T> Function() action, {
    void Function(XmppOperationEvent)? emitFailure,
    bool sharedWork = false,
  }) async {
    active = true;
    try {
      return await runZoned(
        action,
        zoneValues: {XmppManualRefreshReport: this},
      );
    } finally {
      active = false;
      if (emitFailure != null && isSessionCurrent()) {
        for (final operation in failures.values) {
          operation._emitFailure(emitFailure, unsolicited: sharedWork);
        }
      }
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

enum XmppOperationStage { start, end, cancel, failed }

extension XmppOperationStageState on XmppOperationStage {
  bool get isStart => this == XmppOperationStage.start;
  bool get isEnd =>
      this == XmppOperationStage.end || this == XmppOperationStage.failed;
  bool get isCancel => this == XmppOperationStage.cancel;
}

final class XmppOperationEvent extends mox.XmppEvent {
  XmppOperationEvent({
    required this.kind,
    required this.stage,
    this.isSuccess = true,
    this.accountJid,
    this.operationToken,
    this.manualRefresh = false,
    this.trackingTarget,
    this.retryable = false,
    this.error,
  });

  final XmppOperationKind kind;
  final XmppOperationStage stage;
  final bool isSuccess;
  final String? accountJid;
  final Object? operationToken;
  final bool manualRefresh;
  final ({String? jid, int? deviceId})? trackingTarget;
  final bool retryable;
  final Object? error;
}
