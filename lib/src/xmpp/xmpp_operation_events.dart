// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_nodes.dart';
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

final class XmppBootstrapActivity {
  XmppBootstrapActivity({this.group, this.accountJid, this.isCurrent});
  final bool Function()? isCurrent;
  final XmppPubSubOperation? group;
  final String? accountJid;
  final operations = <XmppPubSubOperation>{};
  XmppManualRefreshReport? _manual;
  bool _visibleOnManualRefresh = false;
  final _outcome = Completer<bool>();
  Future<bool>? _notice;
  bool _stepFailed = false;

  static XmppBootstrapActivity? get current {
    final activity =
        Zone.current[XmppBootstrapActivity] as XmppBootstrapActivity?;
    return activity == null || activity._outcome.isCompleted ? null : activity;
  }

  void recordProgress() {
    final operation = group;
    if (operation != null) {
      operation.recordProgress();
      return;
    }
    for (final active in operations) {
      active.recordProgress();
    }
  }

  bool groups(XmppPubSubOperation operation) =>
      group?.kind == operation.kind &&
      (operation.kind != XmppOperationKind.pubSubFetch ||
          group?.node == operation.node ||
          (group?.isFolderSync == true && operation.isFolderSync));

  void recordReadiness(XmppPubSubOperation operation, bool ready) {
    if (!ready && groups(operation)) _stepFailed = true;
  }

  void join(
    XmppManualRefreshReport report,
    void Function(XmppOperationEvent) emit,
  ) {
    _manual = report;
    for (final operation in operations) {
      operation.join(report, emit);
    }
  }

  void showForManualRefresh(
    void Function(XmppOperationEvent) emit, {
    Future<void>? retainFailureUntil,
  }) {
    if (isCurrent?.call() == false) return;
    _visibleOnManualRefresh = true;
    for (final operation in operations) {
      operation._showForManualRefresh(emit);
      if (operation._succeeded == false &&
          operation._emittedStage?.isEnd == true) {
        operation._deferredFailureRetention = retainFailureUntil;
        operation._emittedStage = XmppOperationStage.failed;
        operation._restoreFailure(emit);
      }
    }
  }

  Future<void> run(Future<void> Function() action) async {
    var completed = false;
    try {
      await runZoned(action, zoneValues: {XmppBootstrapActivity: this});
      completed = true;
    } finally {
      _outcome.complete(completed && !_stepFailed);
      await _notice;
    }
  }

  void _startNotice(void Function(XmppOperationEvent) emit) {
    _notice ??= group!.run(
      visible: true,
      emit: emit,
      action: () => _outcome.future,
      succeeded: (ok) => ok,
    );
  }

  Future<T> _step<T>(
    XmppPubSubOperation child,
    void Function(XmppOperationEvent) emit,
    Future<T> Function() action,
    bool Function(T) succeeded,
  ) async {
    _startNotice(emit);
    var ok = false;
    try {
      final result = await action();
      ok = succeeded(result);
      return result;
    } finally {
      recordProgress();
      if (!ok) _stepFailed = true;
      SafeLogging.traceRefresh(
        'sync step node=${child.node} kind=${child.kind.name} success=$ok',
      );
    }
  }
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
    return XmppPubSubOperation._waitTimeout(node, kind)
      .._accountJid = _accountJid;
  }

  XmppPubSubOperation get waitFailure =>
      _succeeded == false ? this : waitTimeout;

  bool get isFolderSync => isFolderNode(node);

  static bool isFolderNode(String? node) =>
      node == recipientFolderRulesPubSubNode ||
      node == folderCatalogNode ||
      node?.startsWith('$folderCatalogNode/') == true;

  String? featureLabel(AppLocalizations l10n) => switch (node) {
    mox.mamXmlns when _waitTimedOut => l10n.chatCapabilityMessageHistory,
    settingsPubSubNode => l10n.settingsButtonLabel,
    chatSettingsPubSubNode => l10n.chatSettings,
    contactsPubSubNode => l10n.homeTabContacts,
    remindersPubSubNode => l10n.calendarRemindersTitle,
    meetingAttendancePubSubNode => l10n.homeRailCalendar,
    mdsDisplayedPubSubNode => l10n.chatCapabilityReadReceipts,
    _ when isFolderSync => l10n.homeTabFolders,
    _ => null,
  };

  String failureMessage(AppLocalizations l10n) {
    final feature = featureLabel(l10n);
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

  XmppManualRefreshReport? _manual;
  Future<void>? _deferredFailureRetention;
  bool _visibleOnManualRefresh = false;
  String? _accountJid;
  int _progressRevision = 0;
  int get progressRevision => _progressRevision;
  void recordProgress() => _progressRevision++;
  Future<void>? get retainFailureUntil =>
      _manual?.retainFailureUntil ?? _deferredFailureRetention;

  void join(
    XmppManualRefreshReport report,
    void Function(XmppOperationEvent) emit,
  ) {
    final wasManual = _manual?.active == true;
    _manual = report;
    if (!wasManual && _succeeded == false && report.isSessionCurrent()) {
      if (identical(report.failures.putIfAbsent(node, () => this), this)) {
        _emittedStage = XmppOperationStage.failed;
        _restoreFailure(emit);
      }
    } else if (!wasManual) {
      _showForManualRefresh(emit);
    }
  }

  void _showForManualRefresh(void Function(XmppOperationEvent) emit) {
    if (_visibleOnManualRefresh) return;
    _visibleOnManualRefresh = true;
    if (_emittedStage == XmppOperationStage.start) {
      emit(
        XmppOperationEvent(
          kind: kind,
          stage: XmppOperationStage.start,
          operationToken: this,
          manualRefresh: true,
          accountJid: _accountJid,
        ),
      );
    }
  }

  void _send(
    void Function(XmppOperationEvent) emit,
    XmppOperationStage stage,
    bool success,
  ) {
    if (_emittedStage?.isEnd == true || _emittedStage == stage) return;
    _emittedStage = stage;
    if (stage.isEnd) _succeeded = success;
    _emit(emit, stage, success);
  }

  void _emit(
    void Function(XmppOperationEvent) emit,
    XmppOperationStage stage,
    bool success,
  ) {
    emit(
      XmppOperationEvent(
        kind: kind,
        stage: stage,
        operationToken: this,
        accountJid: _accountJid,
        manualRefresh:
            _visibleOnManualRefresh ||
            _manual != null ||
            XmppManualRefreshReport.current != null,
        isSuccess: success,
        error: success ? null : this,
      ),
    );
  }

  void start(void Function(XmppOperationEvent) emit) {
    _manual ??= XmppManualRefreshReport.current;
    _send(emit, XmppOperationStage.start, true);
  }

  void finish(void Function(XmppOperationEvent) emit, {required bool success}) {
    if (_emittedStage == XmppOperationStage.cancel) return;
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

  void _restoreFailure(void Function(XmppOperationEvent) emit) {
    if (_emittedStage != XmppOperationStage.failed) return;
    _emit(emit, XmppOperationStage.failed, false);
  }

  Future<T> runListRefresh<T>({
    required String accountJid,
    required bool Function() isCurrent,
    required void Function(XmppOperationEvent) emit,
    required Future<T> Function() action,
    required bool Function(T) succeeded,
  }) async {
    final activity = XmppBootstrapActivity(
      group: this,
      accountJid: accountJid,
      isCurrent: isCurrent,
    );
    late final T result;
    await activity.run(() async {
      _showForManualRefresh(emit);
      activity._startNotice(emit);
      var ok = false;
      try {
        result = await action();
        ok = succeeded(result);
      } finally {
        if (!ok) _cancelProgress(emit);
      }
    });
    return result;
  }

  Future<T> run<T>({
    required bool visible,
    required void Function(XmppOperationEvent) emit,
    required Future<T> Function() action,
    required bool Function(T) succeeded,
  }) async {
    if (!visible) return action();
    final activity = XmppBootstrapActivity.current;
    if (activity != null &&
        activity.groups(this) &&
        !identical(activity.group, this)) {
      return activity._step(this, emit, action, succeeded);
    }
    _accountJid = activity?.accountJid;
    if (activity?._visibleOnManualRefresh == true) _showForManualRefresh(emit);
    final report = _manual =
        activity?._manual ?? XmppManualRefreshReport.current;
    final observed = activity?.operations;
    observed?.add(this);
    report?._pending.add(this);
    if (activity?.isCurrent?.call() != false &&
        (report == null ||
            (report.isSessionCurrent() &&
                !report.failures.containsKey(node)))) {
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
      final reporting = _manual;
      if (activity?.isCurrent?.call() == false) {
        _cancelProgress(emit);
      } else if (reporting == null) {
        finish(emit, success: success);
      } else if (reporting.isSessionCurrent()) {
        if (success) {
          if (_emittedStage == XmppOperationStage.start) {
            finish(emit, success: true);
          }
        } else if (identical(
          reporting.failures.putIfAbsent(node, () => this),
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
  final _settled = Completer<void>();
  Set<XmppManualRefreshReport>? _callers;
  Completer<void>? _callersSettled;

  void attach(
    XmppManualRefreshReport caller, {
    void Function(XmppOperationEvent)? emitFailure,
  }) {
    final callers = _callers ??= {};
    if (!caller.active || caller._settled.isCompleted || !callers.add(caller)) {
      return;
    }
    if (callers.length == 1) {
      _callersSettled = Completer<void>();
      if (emitFailure != null && isSessionCurrent()) {
        for (final failure in failures.values) {
          failure._restoreFailure(emitFailure);
        }
      }
    }
    unawaited(
      caller._settled.future.then((_) {
        callers.remove(caller);
        if (callers.isEmpty) _callersSettled!.complete();
      }),
    );
  }

  Future<void>? get retainFailureUntil {
    if (_callers case final callers?) {
      return callers.isEmpty ? null : _callersSettled!.future;
    }
    return active && !_settled.isCompleted ? _settled.future : null;
  }

  void releaseFeedback() {
    if (!_settled.isCompleted) _settled.complete();
  }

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

  Future<void> waitForArchiveImport(Future<void> archive) async {
    final operation = XmppPubSubOperation.globalHistory();
    _pending.add(operation);
    try {
      await archive;
    } on Exception {
      failures.putIfAbsent(operation.node, () => operation);
      rethrow;
    } finally {
      _pending.remove(operation);
    }
  }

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
          operation._manual ??= this;
          operation._emitFailure(emitFailure, unsolicited: sharedWork);
        }
      }
      releaseFeedback();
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
    final kind = switch (operation) {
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
