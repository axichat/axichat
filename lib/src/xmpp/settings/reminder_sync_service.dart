// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

mixin ReminderSyncService on XmppBase, BaseStreamService
    implements ReminderService {
  final AsyncQueue _reminderRuleOperations = AsyncQueue();
  final AsyncQueue _reminderSyncOperations = AsyncQueue();

  RegisteredStateKey _reminderRulesKey(String account) =>
      XmppStateStore.registerKey(
        'reminder_rules:${Uri.encodeComponent(account)}',
      );

  String _reminderAccount() {
    final account = normalizedBareAddressValue(myJid);
    if (account == null) throw XmppAbortedException();
    return account;
  }

  Map<ReminderTarget, ReminderRule> _readReminderRules(Object? value) {
    if (value == null) return const {};
    if (value is! Map) throw const FormatException('Invalid reminder store.');
    final rules = <ReminderTarget, ReminderRule>{};
    for (final entry in value.entries) {
      if (entry.value is! Map) {
        throw const FormatException('Invalid reminder store entry.');
      }
      final rule = ReminderRule.fromJson(
        Map<String, dynamic>.from(entry.value as Map),
      );
      if (entry.key != rule.target.key) {
        throw const FormatException('Inconsistent reminder target.');
      }
      rules[rule.target] = rule;
    }
    return Map.unmodifiable(rules);
  }

  @override
  Stream<Map<ReminderTarget, ReminderRule>> watchReminderRules() {
    final account = _reminderAccount();
    final key = _reminderRulesKey(account);
    return createSingleStateStoreStream(
      watchFunction: (store) async =>
          Stream<Map<ReminderTarget, ReminderRule>>.multi((listener) {
            if (myJid != account) {
              listener.close();
              return;
            }
            final changes = store.watch<Object?>(key: key);
            if (changes == null) {
              listener.addError(XmppAbortedException());
              listener.close();
              return;
            }
            final subscription = changes
                .map(_readReminderRules)
                .listen(
                  listener.add,
                  onError: listener.addError,
                  onDone: listener.close,
                );
            listener
              ..onCancel = subscription.cancel
              ..onPause = subscription.pause
              ..onResume = subscription.resume
              ..add(_readReminderRules(store.read(key: key)));
          }),
    );
  }

  @override
  Future<void> setReminderRule({
    required ReminderTarget target,
    required ReminderPreferences? preferences,
    List<CalendarAlarm>? alarms,
  }) async {
    final account = _reminderAccount();
    if (target.kind != ReminderKind.meeting &&
        target.accountAddress != account) {
      throw const FormatException('The reminder belongs to another account.');
    }
    try {
      await _reminderRuleOperations.run(() async {
        await _dbOpReturning<XmppStateStore, void>((store) async {
          if (myJid != account) throw XmppAbortedException();
          final rules = {
            ..._readReminderRules(store.read(key: _reminderRulesKey(account))),
          };
          final previous = rules[target];
          final now = DateTime.timestamp();
          final updatedAt = previous != null && !now.isAfter(previous.updatedAt)
              ? previous.updatedAt.add(const Duration(microseconds: 1))
              : now;
          rules[target] = ReminderRule(
            target: target,
            updatedAt: updatedAt,
            preferences: preferences?.normalized(),
            alarms: preferences == null && alarms == null
                ? null
                : alarms == null
                ? previous?.alarms
                : List.unmodifiable(alarms),
          );
          await _writeReminderRules(store, account, rules);
        });
      });
    } on XmppUnknownException catch (error, stackTrace) {
      final cause = error.wrapped;
      if (cause is! FileSystemException) rethrow;
      Error.throwWithStackTrace(cause, stackTrace);
    }
    if (protocolActionsReady) {
      fireAndForget(
        () => _syncReminderRule(account, target, _bootstrapOperationEpoch),
        operationName: 'ReminderSyncService.publish',
      );
    }
  }

  Future<void> _writeReminderRules(
    XmppStateStore store,
    String account,
    Map<ReminderTarget, ReminderRule> rules,
  ) async {
    if (myJid != account) throw XmppAbortedException();
    if (!await store.write(
      key: _reminderRulesKey(account),
      value: {for (final rule in rules.values) rule.target.key: rule.toJson()},
    )) {
      throw const FileSystemException('Reminder choices could not be saved.');
    }
  }

  Future<void> _syncReminderRules() async {
    if (!protocolActionsReady) return;
    final account = _reminderAccount();
    final manager = _connection.getManager<RemindersPubSubManager>();
    if (manager == null || !pubSubSupport.canUsePepNodes) return;
    final stream = _bootstrapOperationEpoch;
    await manager.syncOperation.run(
      visible: true,
      emit: emitXmppOperation,
      action: () => _reconcileReminderRules(manager, account, stream),
      succeeded: (_) => true,
    );
  }

  Future<void> _reconcileReminderRules(
    RemindersPubSubManager manager,
    String account,
    int stream,
  ) async {
    await manager.ensureNode(emitOperationEvents: false);
    await manager.subscribe(emitOperationEvents: false);
    _requireReminderStream(account, stream);
    final revision = manager.nodeSession.subscriptionRevision;
    final snapshot = await manager.fetchAllWithStatus(
      emitOperationEvents: false,
    );
    _requireReminderStream(account, stream);
    if (!snapshot.isSuccess) throw XmppSyncIncompleteException();
    final rules = await _mergeReminderRules(account, snapshot.items, stream);
    final remote = {for (final rule in snapshot.items) rule.target: rule};
    for (final rule in rules.values) {
      final existing = remote[rule.target];
      if (existing == null || rule.compareRevision(existing) > 0) {
        await _syncReminderRule(
          account,
          rule.target,
          stream,
          reportSync: false,
        );
        XmppBootstrapActivity.current?.recordProgress();
      }
    }
    _requireReminderStream(account, stream);
    if (!snapshot.isComplete ||
        !manager.nodeSession.configurationConfirmed ||
        !manager.nodeSession.subscriptionReady ||
        revision != manager.nodeSession.subscriptionRevision) {
      throw XmppSyncIncompleteException();
    }
    manager.recordCoverage(stream, revision);
  }

  void _requireReminderStream(String account, int stream) {
    if (myJid != account ||
        _bootstrapRunAborted(stream) ||
        !protocolActionsReady) {
      throw XmppAbortedException();
    }
  }

  Future<void> _syncReminderRule(
    String account,
    ReminderTarget target,
    int stream, {
    bool reportSync = true,
  }) => _reminderSyncOperations.run(() async {
    _requireReminderStream(account, stream);
    final manager = _connection.getManager<RemindersPubSubManager>();
    if (manager == null || !pubSubSupport.canUsePepNodes) return;
    await manager.syncOperation.run(
      visible: reportSync,
      emit: emitXmppOperation,
      action: () => _reconcileReminderRule(manager, account, target, stream),
      succeeded: (_) => true,
    );
  });

  Future<void> _reconcileReminderRule(
    RemindersPubSubManager manager,
    String account,
    ReminderTarget target,
    int stream,
  ) async {
    await manager.ensureNode(emitOperationEvents: false);
    _requireReminderStream(account, stream);
    final confirmed = await manager.readItem(
      target.key,
      emitOperationEvents: false,
    );
    _requireReminderStream(account, stream);
    if (!confirmed.success) throw XmppSyncIncompleteException();
    final existing = confirmed.item;
    final rules = await _mergeReminderRules(account, [?existing], stream);
    final local = rules[target];
    _requireReminderStream(account, stream);
    if (local != null &&
        (existing == null || local.compareRevision(existing) > 0) &&
        !await manager.publishItem(local, emitOperationEvents: false)) {
      throw XmppSyncIncompleteException();
    }
  }

  Future<Map<ReminderTarget, ReminderRule>> _mergeReminderRules(
    String account,
    List<ReminderRule> incomingRules,
    int stream,
  ) => _reminderRuleOperations.run(
    () async =>
        await _dbOpReturning<XmppStateStore, Map<ReminderTarget, ReminderRule>>(
          (store) async {
            _requireReminderStream(account, stream);
            final previousRules = _readReminderRules(
              store.read(key: _reminderRulesKey(account)),
            );
            final updates = <ReminderTarget, ReminderRule>{};
            for (final incoming in incomingRules) {
              final previous =
                  updates[incoming.target] ?? previousRules[incoming.target];
              if (previous == null || incoming.compareRevision(previous) > 0) {
                updates[incoming.target] = incoming;
              }
            }
            if (updates.isEmpty) return previousRules;
            final local = {...previousRules, ...updates};
            await _writeReminderRules(store, account, local);
            return local;
          },
        ),
  );

  Future<void> _refreshRemindersDuringCatchUp() async {
    if (!protocolActionsReady || !pubSubSupport.canUsePepNodes) return;
    final manager = _connection.getManager<RemindersPubSubManager>();
    final stream = _bootstrapOperationEpoch;
    if (manager == null || manager.coversStream(stream)) return;
    final account = _reminderAccount();
    const recentRequestTimeout = Duration(seconds: 2);
    final recent = await manager.readLatestItem(timeout: recentRequestTimeout);
    _requireReminderStream(account, stream);
    if (recent.item case final rule? when recent.success) {
      try {
        await _mergeReminderRules(account, [rule], stream);
      } on XmppUnknownException catch (error) {
        if (error.wrapped is! FileSystemException) rethrow;
      }
    }
  }

  @override
  void configureEventHandlers(EventManager<mox.XmppEvent> manager) {
    super.configureEventHandlers(manager);
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: 'ReminderSyncService.sync',
        priority: 0,
        triggers: const {
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
          XmppBootstrapTrigger.manualRefresh,
        },
        finishAfterManualRefresh: true,
        operationName: 'ReminderSyncService.sync',
        run: () async {
          if (_connection.getManager<RemindersPubSubManager>()?.coversStream(
                _bootstrapOperationEpoch,
              ) !=
              true) {
            await _syncReminderRules();
          }
        },
      ),
    );
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: 'ReminderSyncService.refresh',
        priority: 0,
        triggers: const {XmppBootstrapTrigger.manualRefresh},
        operationName: 'ReminderSyncService.refresh',
        run: _refreshRemindersDuringCatchUp,
      ),
    );
    manager.registerHandler<ReminderRuleUpdatedEvent>((event) async {
      final account = event.accountJid;
      if (myJid != account) return;
      final localRevisionIsNewer = await _reminderRuleOperations.run(() async {
        return await _dbOpReturning<XmppStateStore, bool>((store) async {
          if (myJid != account) throw XmppAbortedException();
          final rules = {
            ..._readReminderRules(store.read(key: _reminderRulesKey(account))),
          };
          final previous = rules[event.rule.target];
          if (previous != null) {
            final comparison = previous.compareRevision(event.rule);
            if (comparison >= 0) return comparison > 0;
          }
          rules[event.rule.target] = event.rule;
          await _writeReminderRules(store, account, rules);
          return false;
        });
      });
      if (localRevisionIsNewer && myJid == account) {
        await _syncReminderRule(
          account,
          event.rule.target,
          _bootstrapOperationEpoch,
        );
      }
    });
  }

  @override
  List<mox.XmppManagerBase> get pubSubFeatureManagers => [
    ...super.pubSubFeatureManagers,
    RemindersPubSubManager(),
  ];

  @override
  List<String> get discoFeatures => [
    ...super.discoFeatures,
    RemindersPubSubManager.notifyFeature,
  ];

  @override
  Future<void> _reset() async {
    await _reminderRuleOperations.pending;
    await super._reset();
  }
}
