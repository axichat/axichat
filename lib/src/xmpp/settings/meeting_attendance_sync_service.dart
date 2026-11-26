// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

mixin MeetingAttendanceSyncService on XmppBase, BaseStreamService
    implements MeetingAttendanceService {
  final AsyncQueue _attendanceRuleOperations = AsyncQueue();
  final AsyncQueue _attendanceSyncOperations = AsyncQueue();

  RegisteredStateKey _attendanceRulesKey(String account) =>
      XmppStateStore.registerKey(
        'meeting_attendance:${Uri.encodeComponent(account)}',
      );

  String _attendanceAccount() {
    final account = normalizedBareAddressValue(myJid);
    if (account == null) throw XmppAbortedException();
    return account;
  }

  Map<String, MeetingAttendanceChoice> _readMeetingAttendanceChoices(
    Object? value,
  ) {
    if (value == null) return const {};
    if (value is! Map) throw const FormatException('Invalid attendance store.');
    final rules = <String, MeetingAttendanceChoice>{};
    for (final entry in value.entries) {
      if (entry.value is! Map) {
        throw const FormatException('Invalid attendance store entry.');
      }
      final rule = MeetingAttendanceChoice.fromJson(
        Map<String, dynamic>.from(entry.value as Map),
      );
      if (entry.key != rule.key) {
        throw const FormatException('Inconsistent attendance target.');
      }
      rules[rule.key] = rule;
    }
    return Map.unmodifiable(rules);
  }

  @override
  Stream<Map<String, MeetingAttendanceChoice>> watchMeetingAttendance() {
    final account = _attendanceAccount();
    final key = _attendanceRulesKey(account);
    return createSingleStateStoreStream(
      watchFunction: (store) async =>
          Stream<Map<String, MeetingAttendanceChoice>>.multi((listener) {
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
                .map(_readMeetingAttendanceChoices)
                .listen(
                  listener.add,
                  onError: listener.addError,
                  onDone: listener.close,
                );
            listener
              ..onCancel = subscription.cancel
              ..onPause = subscription.pause
              ..onResume = subscription.resume
              ..add(_readMeetingAttendanceChoices(store.read(key: key)));
          }),
    );
  }

  @override
  Future<void> saveMeetingAttendance(MeetingAttendanceChoice choice) async {
    late final String account;
    try {
      account = _attendanceAccount();
      await _attendanceRuleOperations.run(() async {
        await _dbOpReturning<XmppStateStore, void>((store) async {
          if (myJid != account) throw XmppAbortedException();
          final rules = {
            ..._readMeetingAttendanceChoices(
              store.read(key: _attendanceRulesKey(account)),
            ),
          };
          final previous = rules[choice.key];
          rules[choice.key] =
              previous != null && !choice.updatedAt.isAfter(previous.updatedAt)
              ? MeetingAttendanceChoice(
                  accountAddress: choice.accountAddress,
                  uid: choice.uid,
                  sequence: choice.sequence,
                  status: choice.status,
                  updatedAt: previous.updatedAt.add(
                    const Duration(microseconds: 1),
                  ),
                )
              : choice;
          await _writeMeetingAttendanceChoices(store, account, rules);
        });
      });
    } on XmppUnknownException catch (error, stackTrace) {
      final cause = error.wrapped;
      if (cause is! FileSystemException) rethrow;
      Error.throwWithStackTrace(cause, stackTrace);
    } on XmppAbortedException {
      throw const MeetingAttendanceSaveException();
    }
    if (protocolActionsReady) {
      fireAndForget(
        _syncMeetingAttendanceChoices,
        operationName: 'MeetingAttendanceSyncService.publish',
      );
    }
  }

  Future<void> _writeMeetingAttendanceChoices(
    XmppStateStore store,
    String account,
    Map<String, MeetingAttendanceChoice> rules,
  ) async {
    if (myJid != account) throw XmppAbortedException();
    if (!await store.write(
      key: _attendanceRulesKey(account),
      value: {for (final rule in rules.values) rule.key: rule.toJson()},
    )) {
      throw const FileSystemException('Attendance could not be saved.');
    }
  }

  Future<void> _syncMeetingAttendanceChoices() => _attendanceSyncOperations.run(
    () async {
      if (!protocolActionsReady) return;
      final account = _attendanceAccount();
      final manager = _connection.getManager<MeetingAttendancePubSubManager>();
      if (manager == null || !pubSubSupport.canUsePepNodes) return;
      await manager.ensureNode();
      await manager.subscribe();
      final stream = _bootstrapOperationEpoch;
      final revision = manager.nodeSession.subscriptionRevision;
      final snapshot = await manager.fetchAllWithStatus();
      if (!snapshot.isSuccess || myJid != account) return;
      final rules = await _attendanceRuleOperations.run(
        () async =>
            await _dbOpReturning<
              XmppStateStore,
              Map<String, MeetingAttendanceChoice>
            >((store) async {
              if (myJid != account) throw XmppAbortedException();
              final local = {
                ..._readMeetingAttendanceChoices(
                  store.read(key: _attendanceRulesKey(account)),
                ),
              };
              for (final incoming in snapshot.items) {
                final previous = local[incoming.key];
                if (previous == null ||
                    incoming.compareRevision(previous) > 0) {
                  local[incoming.key] = incoming;
                }
              }
              await _writeMeetingAttendanceChoices(store, account, local);
              return local;
            }),
      );
      final remote = {for (final rule in snapshot.items) rule.key: rule};
      for (final rule in rules.values) {
        if (myJid != account || !protocolActionsReady) return;
        var existing = remote[rule.key];
        if (existing == null) {
          final confirmed = await manager.readItem(manager.itemIdOf(rule));
          if (myJid != account || !protocolActionsReady) return;
          if (!confirmed.success) throw XmppSyncIncompleteException();
          existing = confirmed.item;
        }
        if (existing == null || rule.compareRevision(existing) > 0) {
          if (!await manager.publishItem(rule)) {
            throw XmppSyncIncompleteException();
          }
        }
      }
      if (snapshot.isComplete && _bootstrapOperationEpoch == stream) {
        manager.recordCoverage(stream, revision);
      }
    },
  );

  @override
  void configureEventHandlers(EventManager<mox.XmppEvent> manager) {
    super.configureEventHandlers(manager);
    registerBootstrapOperation(
      XmppBootstrapOperation(
        key: 'MeetingAttendanceSyncService.sync',
        finishAfterManualRefresh: true,
        priority: 0,
        triggers: const {
          XmppBootstrapTrigger.fullNegotiation,
          XmppBootstrapTrigger.resumedNegotiation,
          XmppBootstrapTrigger.manualRefresh,
        },
        operationName: 'MeetingAttendanceSyncService.sync',
        run: () async {
          if (_connection
                  .getManager<MeetingAttendancePubSubManager>()
                  ?.coversStream(_bootstrapOperationEpoch) !=
              true) {
            await _syncMeetingAttendanceChoices();
          }
        },
      ),
    );
    manager.registerHandler<MeetingAttendanceUpdatedEvent>((event) async {
      final account = event.accountJid;
      if (myJid != account) return;
      final localRevisionIsNewer = await _attendanceRuleOperations.run(
        () async {
          return await _dbOpReturning<XmppStateStore, bool>((store) async {
            if (myJid != account) throw XmppAbortedException();
            final rules = {
              ..._readMeetingAttendanceChoices(
                store.read(key: _attendanceRulesKey(account)),
              ),
            };
            final previous = rules[event.rule.key];
            if (previous != null) {
              final comparison = previous.compareRevision(event.rule);
              if (comparison >= 0) return comparison > 0;
            }
            rules[event.rule.key] = event.rule;
            await _writeMeetingAttendanceChoices(store, account, rules);
            return false;
          });
        },
      );
      if (localRevisionIsNewer && myJid == account) {
        await _syncMeetingAttendanceChoices();
      }
    });
  }

  @override
  List<mox.XmppManagerBase> get pubSubFeatureManagers => [
    ...super.pubSubFeatureManagers,
    MeetingAttendancePubSubManager(),
  ];

  @override
  List<String> get discoFeatures => [
    ...super.discoFeatures,
    MeetingAttendancePubSubManager.notifyFeature,
  ];

  @override
  Future<void> _reset() async {
    await _attendanceRuleOperations.pending;
    await super._reset();
  }
}
