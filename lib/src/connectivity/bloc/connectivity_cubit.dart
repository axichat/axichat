// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:axichat/src/common/history_import.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/email/models/email_account.dart';
import 'package:axichat/src/xmpp/linked/linked_xmpp_account_service.dart';
import 'package:async/async.dart';
import 'package:stream_transform/stream_transform.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/network_availability.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/models/email_sync_state.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';

part 'connectivity_state.dart';

class ConnectivityCubit extends Cubit<ConnectivityState> {
  ConnectivityCubit({
    required XmppBase xmppBase,
    required bool emailEnabled,
    bool xmppEnabled = true,
    LinkedXmppAccountService? linkedXmpp,
    EmailService? emailService,
    Stream<NetworkAvailability>? networkAvailabilityStream,
    NetworkAvailability? initialNetworkAvailability,
  }) : _linkedXmpp = linkedXmpp,
       _xmppEnabled = xmppEnabled,
       _xmppBase = xmppBase,
       _emailEnabled = emailEnabled,
       _emailService = emailService,
       _networkAvailabilityStream =
           networkAvailabilityStream ??
           NetworkAvailabilityService.instance.stream,
       _ownsNetworkAvailabilityService = networkAvailabilityStream == null,
       _networkAvailability =
           initialNetworkAvailability ??
           NetworkAvailabilityService.instance.current,
       super(
         stateMap(
           xmppBase.connectionState,
           emailState:
               emailService?.syncState ?? const EmailSyncState.uninitialized(),
           emailEnabled: emailEnabled,
           demoOffline: xmppBase.demoOfflineMode,
           hasActiveEmailSession:
               emailEnabled &&
               (emailService?.hasActiveSession ?? false) &&
               (emailService?.isRunning ?? false),
           networkAvailability:
               initialNetworkAvailability ??
               NetworkAvailabilityService.instance.current,
         ),
       ) {
    _connectivitySubscription = _xmppBase.connectivityStream.listen(
      (e) => emit(
        stateMap(
          e,
          emailState: state.emailState,
          emailEnabled: state.emailEnabled,
          demoOffline: _xmppBase.demoOfflineMode,
          hasActiveEmailSession: _hasActiveEmailSession,
          networkAvailability: _networkAvailability,
        ),
      ),
    );
    _emailSyncSubscription = _emailService?.syncStateStream.listen(
      _handleEmailSyncState,
    );
    _emailReadySubscription = _emailService?.readyTransitionStream.listen(
      _handleEmailReadyTransition,
    );
    _networkAvailabilitySubscription = _networkAvailabilityStream.listen(
      _handleNetworkAvailability,
    );
    if (_ownsNetworkAvailabilityService) {
      fireAndForget(
        () => NetworkAvailabilityService.instance.start(),
        operationName: 'ConnectivityCubit.startNetworkAvailabilityService',
      );
    }
  }

  static ConnectivityState stateMap(
    ConnectionState connectionState, {
    required EmailSyncState emailState,
    required bool emailEnabled,
    required bool demoOffline,
    bool hasActiveEmailSession = false,
    NetworkAvailability networkAvailability = NetworkAvailability.unknown,
  }) {
    if (SafeLogging.historyDiagnosticsEnabled) {
      SafeLogging.traceHistory(
        'connectivity network=${networkAvailability.name} '
        'xmpp=${connectionState.name} email=${emailState.status.name}',
      );
    }
    return switch (connectionState) {
      ConnectionState.connected => ConnectivityConnected(
        emailState: emailState,
        emailEnabled: emailEnabled,
        demoOffline: demoOffline,
        hasActiveEmailSession: hasActiveEmailSession,
        networkAvailability: networkAvailability,
      ),
      ConnectionState.connecting => ConnectivityConnecting(
        emailState: emailState,
        emailEnabled: emailEnabled,
        demoOffline: demoOffline,
        hasActiveEmailSession: hasActiveEmailSession,
        networkAvailability: networkAvailability,
      ),
      ConnectionState.notConnected => ConnectivityNotConnected(
        emailState: emailState,
        emailEnabled: emailEnabled,
        demoOffline: demoOffline,
        hasActiveEmailSession: hasActiveEmailSession,
        networkAvailability: networkAvailability,
      ),
      ConnectionState.error => ConnectivityError(
        emailState: emailState,
        emailEnabled: emailEnabled,
        demoOffline: demoOffline,
        hasActiveEmailSession: hasActiveEmailSession,
        networkAvailability: networkAvailability,
      ),
    };
  }

  final XmppBase _xmppBase;
  bool _xmppEnabled;
  EmailService? _emailService;
  final LinkedXmppAccountService? _linkedXmpp;

  Stream<void> get historyChanges => stream.startWith(state).switchMap((_) {
    final email = _emailService;
    final linked = _linkedXmpp;
    return StreamGroup.merge<void>([
      Stream<void>.value(null),
      if (_xmppBase case final MessageService service when _xmppEnabled)
        service.principalHistoryImports.updates,
      if (_emailEnabled && email != null) ...[
        email.historyImports.updates,
        email.externalAccountsStream.map<void>((_) {}),
      ],
      if (_xmppEnabled && linked != null) ...[
        linked.historyImports.updates,
        linked.statusStream.map<void>((_) {}),
        linked.archiveDiscoveryPhaseStream.map<void>((_) {}),
      ],
    ]);
  });

  List<HistoryProgress> get historyProgress => [
    if (_xmppBase case final MessageService service when _xmppEnabled)
      ...service.principalHistoryImports.progress,
    if (_emailEnabled) ...?_emailService?.historyImports.progress,
    if (_linkedXmpp case final linked? when _xmppEnabled)
      ...linked.historyImports.progress,
  ];

  Map<HistorySource, bool> get historySources {
    final email = _emailService;
    final linked = _linkedXmpp;
    final principal = _xmppBase.myJid;
    return {
      if (_xmppEnabled && _xmppBase is MessageService && principal != null)
        HistorySource(MessageTransport.xmpp, principal):
            state is ConnectivityConnected,
      if (_xmppEnabled && linked != null)
        for (final e in linked.statuses.entries)
          HistorySource(MessageTransport.xmpp, e.key):
              linked.canImportHistory(e.key) &&
              (e.value == LinkedXmppAccountStatus.connected ||
                  e.value == LinkedXmppAccountStatus.encryptionUnavailable),
      if (_emailEnabled && email != null) ...{
        if (email.activeAccount case final account?)
          HistorySource(MessageTransport.email, account.address):
              email.hasActiveSession,
        for (final account in email.externalAccounts.accounts)
          HistorySource(
            MessageTransport.email,
            account.address,
          ): switch (account.status) {
            ExternalEmailAccountStatus.configured ||
            ExternalEmailAccountStatus.connected => true,
            _ => false,
          },
      },
    };
  }

  Stream<int> storedHistoryCount(HistorySource source) async* {
    if (!historySources.containsKey(source)) return;
    final db = await _xmppBase.database;
    yield* db.watchStoredHistoryCount(source.address, source.transport);
  }

  Future<String?> historySentFolder(HistorySource source) async {
    if (!source.transport.isEmail || historySources[source] != true) {
      return null;
    }
    return _emailService?.historySentFolder(source.address);
  }

  Future<void> importHistory(
    HistorySource source,
    int limit, {
    String? sentFolder,
    String? confirmAlias,
    bool chooseSentFolder = false,
  }) async {
    if (historySources[source] != true) throw const HistoryImportUnavailable();
    switch (source.transport) {
      case MessageTransport.xmpp:
        if (source.address == _xmppBase.myJid && _xmppBase is MessageService) {
          await _xmppBase.importPrincipalHistory(source.address, limit);
        } else {
          await _linkedXmpp!.importHistory(source.address, limit);
        }
      case MessageTransport.email:
        await _emailService!.importInboxHistory(
          source.address,
          limit,
          sentFolder: sentFolder,
          confirmAlias: confirmAlias,
          chooseSentFolder: chooseSentFolder,
        );
    }
  }

  void pauseHistory(HistorySource source) {
    if (source.transport.isEmail) _emailService?.historyImports.pause(source);
  }

  HistoryProgress? dismissedHistoryProgress(HistorySource source) =>
      switch (source.transport) {
        MessageTransport.email =>
          _emailService?.historyImports.dismissedProgress(source),
        MessageTransport.xmpp
            when source.address == _xmppBase.myJid &&
                _xmppBase is MessageService =>
          _xmppBase.principalHistoryImports.dismissedProgress(source),
        MessageTransport.xmpp => _linkedXmpp?.historyImports.dismissedProgress(
          source,
        ),
      };

  void dismissHistory(HistorySource source) {
    switch (source.transport) {
      case MessageTransport.xmpp:
        if (source.address == _xmppBase.myJid && _xmppBase is MessageService) {
          _xmppBase.principalHistoryImports.dismiss(source);
        } else {
          _linkedXmpp?.historyImports.dismiss(source);
        }
      case MessageTransport.email:
        _emailService?.historyImports.dismiss(source);
    }
  }

  bool _emailEnabled;
  final Stream<NetworkAvailability> _networkAvailabilityStream;
  final bool _ownsNetworkAvailabilityService;
  NetworkAvailability _networkAvailability;

  String? get defaultEmailSenderDisplayName =>
      _emailService?.defaultSenderDisplayName;

  bool get _hasActiveEmailSession =>
      _emailEnabled &&
      (_emailService?.hasActiveSession ?? false) &&
      (_emailService?.isRunning ?? false);

  late final StreamSubscription<ConnectionState> _connectivitySubscription;
  StreamSubscription<EmailSyncState>? _emailSyncSubscription;
  StreamSubscription<void>? _emailReadySubscription;
  late final StreamSubscription<NetworkAvailability>
  _networkAvailabilitySubscription;

  void _handleEmailSyncState(EmailSyncState emailState) {
    emit(
      stateMap(
        _xmppBase.connectionState,
        emailState: emailState,
        emailEnabled: _emailEnabled,
        demoOffline: _xmppBase.demoOfflineMode,
        hasActiveEmailSession: _hasActiveEmailSession,
        networkAvailability: _networkAvailability,
      ),
    );
  }

  void _handleEmailReadyTransition(void _) {
    emit(
      stateMap(
        _xmppBase.connectionState,
        emailState: state.emailState,
        emailEnabled: _emailEnabled,
        demoOffline: _xmppBase.demoOfflineMode,
        hasActiveEmailSession: _hasActiveEmailSession,
        networkAvailability: _networkAvailability,
      ),
    );
  }

  void _handleNetworkAvailability(NetworkAvailability availability) {
    _networkAvailability = availability;
    emit(
      stateMap(
        _xmppBase.connectionState,
        emailState: state.emailState,
        emailEnabled: state.emailEnabled,
        demoOffline: _xmppBase.demoOfflineMode,
        hasActiveEmailSession: _hasActiveEmailSession,
        networkAvailability: availability,
      ),
    );
  }

  Future<void> updateTransportContext({
    required bool xmppEnabled,
    required bool emailEnabled,
    EmailService? emailService,
  }) async {
    if (_xmppEnabled == xmppEnabled &&
        _emailEnabled == emailEnabled &&
        identical(_emailService, emailService)) {
      return;
    }
    _emailEnabled = emailEnabled;
    _xmppEnabled = xmppEnabled;
    final emailSub = _emailSyncSubscription;
    _emailSyncSubscription = null;
    final emailReadySub = _emailReadySubscription;
    _emailReadySubscription = null;
    await emailSub?.cancel();
    await emailReadySub?.cancel();
    _emailService = emailService;
    if (emailService != null) {
      _emailSyncSubscription = emailService.syncStateStream.listen(
        _handleEmailSyncState,
      );
      _emailReadySubscription = emailService.readyTransitionStream.listen(
        _handleEmailReadyTransition,
      );
    }
    emit(
      stateMap(
        _xmppBase.connectionState,
        emailState:
            emailService?.syncState ?? const EmailSyncState.uninitialized(),
        emailEnabled: _emailEnabled,
        demoOffline: _xmppBase.demoOfflineMode,
        hasActiveEmailSession: _hasActiveEmailSession,
        networkAvailability: _networkAvailability,
      ),
    );
  }

  Future<void> resetDemoInteractivePhase() async {
    final xmppBase = _xmppBase;
    if (xmppBase is! XmppService) return;
    await xmppBase.resetDemoInteractivePhase();
    emit(
      stateMap(
        _xmppBase.connectionState,
        emailState: state.emailState,
        emailEnabled: state.emailEnabled,
        demoOffline: _xmppBase.demoOfflineMode,
        hasActiveEmailSession: _hasActiveEmailSession,
        networkAvailability: _networkAvailability,
      ),
    );
  }

  Future<void> importExistingEmailHistory({bool force = false}) async {
    final emailService = _emailService;
    if (!_emailEnabled || emailService == null) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    await emailService.importExistingEmailHistory(force: force);
  }

  Future<void> dismissExistingEmailHistoryImportPrompt() async {
    final emailService = _emailService;
    if (!_emailEnabled || emailService == null) {
      return;
    }
    await emailService.dismissExistingEmailHistoryImportPrompt();
  }

  @override
  Future<void> close() async {
    await _connectivitySubscription.cancel();
    await _emailSyncSubscription?.cancel();
    await _emailReadySubscription?.cancel();
    await _networkAvailabilitySubscription.cancel();
    if (_ownsNetworkAvailabilityService) {
      await NetworkAvailabilityService.instance.stop();
    }
    return super.close();
  }
}
