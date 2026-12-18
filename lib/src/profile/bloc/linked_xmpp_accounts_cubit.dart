// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/linked/linked_xmpp_account_service.dart';
import 'package:bloc/bloc.dart';

part 'linked_xmpp_accounts_state.dart';

class LinkedXmppAccountsCubit extends Cubit<LinkedXmppAccountsState> {
  LinkedXmppAccountsCubit({
    required LinkedXmppAccountService service,
    required String principalJid,
  }) : _service = service,
       super(
         LinkedXmppAccountsState(
           principalJid: principalJid,
           passwordPersistenceAvailable: service.canPersistPasswords,
         ),
       ) {
    _accountsSubscription = service
        .watchAccounts(principalJid)
        .listen((accounts) => emit(state.copyWith(accounts: accounts)));
    _statusSubscription = service.connectionStream.listen(
      (snapshot) => emit(
        state.copyWith(
          statuses: snapshot.statuses,
          connectionFailures: snapshot.failures,
        ),
      ),
    );
    _passwordPersistenceSubscription = service.passwordPersistenceStream.listen(
      (passwordPersistences) =>
          emit(state.copyWith(passwordPersistences: passwordPersistences)),
    );
    _archiveDiscoveryPhaseSubscription = service.archiveDiscoveryPhaseStream
        .listen(
          (phases) => emit(state.copyWith(archiveDiscoveryPhases: phases)),
        );
  }

  final LinkedXmppAccountService _service;
  late final StreamSubscription<List<LinkedXmppAccount>> _accountsSubscription;
  late final StreamSubscription<LinkedXmppConnectionSnapshot>
  _statusSubscription;
  late final StreamSubscription<Map<String, LinkedXmppPasswordPersistence>>
  _passwordPersistenceSubscription;
  late final StreamSubscription<Map<String, LinkedXmppMamSyncPhase>>
  _archiveDiscoveryPhaseSubscription;
  final Set<Future<void>> _outstandingOperations = <Future<void>>{};

  Completer<void>? _saveCancellation;

  void cancelSave() {
    final pending = _saveCancellation;
    if (pending != null && !pending.isCompleted) pending.complete();
  }

  @override
  Future<void> close() async {
    cancelSave();
    while (_outstandingOperations.isNotEmpty) {
      await Future.wait<void>(_outstandingOperations.toList(growable: false));
    }
    await _accountsSubscription.cancel();
    await _statusSubscription.cancel();
    await _passwordPersistenceSubscription.cancel();
    await _archiveDiscoveryPhaseSubscription.cancel();
    return super.close();
  }

  Future<bool> addAccount({
    required String accountJid,
    required String password,
    required bool rememberPassword,
    String? hostOverride,
    int? portOverride,
    LinkedXmppEndpointSecurity? endpointSecurity,
  }) => _runAccountOperation(
    operation: LinkedXmppAccountOperation.saving,
    accountJid: accountJid,
    run: () => _service.addAccount(
      principalJid: state.principalJid,
      accountJid: accountJid,
      password: password,
      callerCancellation: _saveCancellation,
      rememberPassword: rememberPassword,
      hostOverride: hostOverride,
      portOverride: portOverride,
      endpointSecurity: endpointSecurity,
    ),
  );

  Future<bool> updateAccount({
    required String accountJid,
    String? password,
    bool? rememberPassword,
    String? hostOverride,
    int? portOverride,
    LinkedXmppEndpointSecurity? endpointSecurity,
  }) => _runAccountOperation(
    operation: LinkedXmppAccountOperation.saving,
    accountJid: accountJid,
    run: () => _service.updateAccount(
      principalJid: state.principalJid,
      accountJid: accountJid,
      password: password,
      callerCancellation: _saveCancellation,
      rememberPassword: rememberPassword,
      hostOverride: hostOverride,
      portOverride: portOverride,
      endpointSecurity: endpointSecurity,
    ),
  );

  Future<bool> setEnabled({
    required String accountJid,
    required bool enabled,
  }) => _runAccountOperation(
    operation: LinkedXmppAccountOperation.changingEnabled,
    accountJid: accountJid,
    run: () => _service.setEnabled(
      principalJid: state.principalJid,
      accountJid: accountJid,
      enabled: enabled,
    ),
  );

  Future<bool> loadOlderConversations(String accountJid) =>
      _runAccountOperation(
        operation: LinkedXmppAccountOperation.loadingOlderConversations,
        accountJid: accountJid,
        run: () async {
          await _service.loadOlderConversations(
            principalJid: state.principalJid,
            accountJid: accountJid,
          );
        },
      );

  Future<bool> removeAccount(String accountJid) =>
      _trackOperation(() => _removeAccount(accountJid));

  Future<bool> _removeAccount(String accountJid) async {
    emit(
      state.copyWith(
        operation: LinkedXmppAccountOperation.removing,
        pendingAccountJid: accountJid,
        clearFailure: true,
        clearWarning: true,
      ),
    );
    LinkedXmppAccountFailure? failure;
    LinkedXmppAccountWarning? warning;
    try {
      warning = await _service.removeAccount(
        principalJid: state.principalJid,
        accountJid: accountJid,
      );
    } on LinkedXmppAccountException catch (error) {
      failure = error.reason;
    } finally {
      emit(
        state.copyWith(
          operation: LinkedXmppAccountOperation.idle,
          clearPendingAccountJid: true,
          failure: failure,
          clearFailure: failure == null,
          warning: warning,
          clearWarning: warning == null,
        ),
      );
    }
    return failure == null;
  }

  Future<bool> _runAccountOperation({
    required LinkedXmppAccountOperation operation,
    required String accountJid,
    required Future<void> Function() run,
  }) => _trackOperation(() async {
    if (state.busy) return false;
    if (operation == LinkedXmppAccountOperation.saving) {
      _saveCancellation = Completer<void>();
    }
    emit(
      state.copyWith(
        operation: operation,
        pendingAccountJid: accountJid,
        clearFailure: true,
        clearWarning: true,
      ),
    );
    LinkedXmppAccountFailure? failure;
    try {
      await run();
    } on LinkedXmppAccountException catch (error) {
      failure = error.reason;
    } finally {
      _saveCancellation = null;
      if (failure == null) {
        emit(
          state.copyWith(
            operation: LinkedXmppAccountOperation.idle,
            clearPendingAccountJid: true,
            clearFailure: true,
            clearWarning: true,
          ),
        );
      } else {
        emit(
          state.copyWith(
            operation: LinkedXmppAccountOperation.idle,
            clearPendingAccountJid: true,
            failure: failure,
            clearWarning: true,
          ),
        );
      }
    }
    return failure == null;
  });

  Future<T> _trackOperation<T>(Future<T> Function() operation) async {
    final completion = Completer<void>();
    _outstandingOperations.add(completion.future);
    try {
      return await operation();
    } finally {
      completion.complete();
      _outstandingOperations.remove(completion.future);
    }
  }
}
