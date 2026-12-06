// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/email/models/email_sync_state.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/storage/models/email_recipient_models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:axichat/src/xmpp/xmpp_operation_events.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';

part 'home_event.dart';
part 'home_state.dart';

enum _HomeRefreshOutcome {
  success,
  emailFailure,
  xmppFailure,
  failure;

  bool get isSuccess => this == success;

  bool get isFailure => this != success;

  HomeRefreshFailure get visibleFailure => switch (this) {
    _HomeRefreshOutcome.emailFailure => HomeRefreshFailure.email,
    _HomeRefreshOutcome.xmppFailure => HomeRefreshFailure.xmpp,
    _HomeRefreshOutcome.failure => HomeRefreshFailure.both,
    _HomeRefreshOutcome.success => throw StateError(
      'Successful refresh has no failure.',
    ),
  };
}

enum _HomeRefreshTargetOutcome {
  success,
  failure,
  skipped;

  bool get isFailure => this == failure;

  bool get isSuccess => this == success;

  bool get isSkipped => this == skipped;
}

class HomeBloc extends Bloc<HomeEvent, HomeState> {
  HomeBloc({
    required XmppService xmppService,
    EmailService? emailService,
    Future<bool> Function(String jid)? recoverEmailSetup,
    Future<List<String>> Function()? refreshLinkedXmpp,
    required List<HomeTab> tabs,
    Map<HomeTab, SearchFilterId?> initialFilters = const {},
  }) : _xmppService = xmppService,
       _emailService = emailService,
       _recoverEmailSetup = recoverEmailSetup,
       _refreshLinkedXmpp = refreshLinkedXmpp,
       super(HomeState.initial(tabs: tabs, initialFilters: initialFilters)) {
    on<HomeActiveTabChanged>(_onActiveTabChanged);
    on<HomeSearchVisibilityChanged>(_onSearchVisibilityChanged);
    on<HomeSearchToggled>(_onSearchToggled);
    on<HomeSearchCanceled>((event, emit) {
      final slot = event.slot;
      emit(
        state.copyWith(
          active: false,
          searchStates: Map.unmodifiable({
            ...state.searchStates,
            ?slot: TabSearchState(sort: state.stateForSlot(slot).sort),
          }),
        ),
      );
    });
    on<HomeShowAllContactsRequested>((event, emit) {
      const slot = HomeSearchSlot.contacts;
      _emitSearchState(
        emit,
        slot,
        state
            .stateForSlot(slot)
            .copyWith(query: '', filterId: SearchFilterId.all),
      );
    });
    on<HomeSearchQueryChanged>(_onSearchQueryChanged);
    on<HomeSearchSortChanged>(_onSearchSortChanged);
    on<HomeSearchFilterChanged>(_onSearchFilterChanged);
    on<HomeSearchRecipientChanged>(_onSearchRecipientChanged);
    on<HomeRefreshRequested>(_onRefreshRequested);
    on<HomeRefreshStatusCleared>(_onRefreshStatusCleared);
    on<HomeEmailServiceChanged>(_onEmailServiceChanged);
    on<_HomeEmailUnreadRefreshRequested>(_onEmailUnreadRefreshRequested);
    _attachEmailSyncSubscription(emailService);
  }

  final XmppService _xmppService;
  final Future<bool> Function(String jid)? _recoverEmailSetup;
  final Future<List<String>> Function()? _refreshLinkedXmpp;
  final Logger _log = Logger('HomeBloc');
  EmailService? _emailService;
  StreamSubscription<void>? _emailSyncSubscription;
  EmailService? _emailSyncSubscriptionService;
  Future<void>? _emailSyncSubscriptionTask;
  ({Future<_HomeRefreshOutcome> result, XmppManualRefreshReport report})?
  _syncTask;
  Future<void>? _silentSyncTask;
  bool _acceptsRefreshRequests = true;

  void _onActiveTabChanged(
    HomeActiveTabChanged event,
    Emitter<HomeState> emit,
  ) {
    if (state.activeTab == event.tab) {
      return;
    }
    if (event.tab != null && !state.tabs.contains(event.tab)) {
      return;
    }
    emit(state.copyWith(activeTab: event.tab));
  }

  void _onSearchVisibilityChanged(
    HomeSearchVisibilityChanged event,
    Emitter<HomeState> emit,
  ) {
    if (state.active == event.active) {
      return;
    }
    emit(state.copyWith(active: event.active));
  }

  void _onSearchToggled(HomeSearchToggled event, Emitter<HomeState> emit) {
    emit(state.copyWith(active: !state.active));
  }

  void _onSearchQueryChanged(
    HomeSearchQueryChanged event,
    Emitter<HomeState> emit,
  ) {
    final targetSlot = _resolveSearchSlot(tab: event.tab, slot: event.slot);
    if (targetSlot == null) {
      return;
    }
    final current = state.stateForSlot(targetSlot);
    _emitSearchState(emit, targetSlot, current.copyWith(query: event.value));
  }

  void _onSearchSortChanged(
    HomeSearchSortChanged event,
    Emitter<HomeState> emit,
  ) {
    final targetSlot = _resolveSearchSlot(tab: event.tab, slot: event.slot);
    if (targetSlot == null) {
      return;
    }
    final current = state.stateForSlot(targetSlot);
    _emitSearchState(emit, targetSlot, current.copyWith(sort: event.sort));
  }

  void _onSearchFilterChanged(
    HomeSearchFilterChanged event,
    Emitter<HomeState> emit,
  ) {
    final targetSlot = _resolveSearchSlot(tab: event.tab, slot: event.slot);
    if (targetSlot == null) {
      return;
    }
    final current = state.stateForSlot(targetSlot);
    _emitSearchState(
      emit,
      targetSlot,
      current.copyWith(filterId: event.filterId),
    );
  }

  void _onSearchRecipientChanged(
    HomeSearchRecipientChanged event,
    Emitter<HomeState> emit,
  ) {
    final current = state.stateForSlot(event.slot);
    _emitSearchState(
      emit,
      event.slot,
      event.bySender
          ? current.copyWith(sender: event.recipient)
          : current.copyWith(recipient: event.recipient),
    );
  }

  Future<void> _onRefreshRequested(
    HomeRefreshRequested event,
    Emitter<HomeState> emit,
  ) async {
    if (!_acceptsRefreshRequests) return;
    await _runSync(emit, _runRefreshGesture);
  }

  Future<void> _onEmailUnreadRefreshRequested(
    _HomeEmailUnreadRefreshRequested event,
    Emitter<HomeState> emit,
  ) async {
    await _runSilentSync(_runEmailUnreadRefreshGesture);
  }

  Future<void> _runSync(
    Emitter<HomeState> emit,
    Future<_HomeRefreshOutcome> Function() action,
  ) async {
    final pending = _syncTask;
    if (pending != null) {
      await pending.result;
      return;
    }

    emit(
      state.copyWith(
        refreshStatus: RequestStatus.loading,
        refreshFailure: null,
        failedLinkedAccounts: const [],
        xmppRefreshStage: null,
      ),
    );

    final timer = Stopwatch()..start();
    SafeLogging.traceRefresh('pull start');
    final epoch = _xmppService.lifecycleEpoch;
    final report = XmppManualRefreshReport(
      isSessionCurrent: () => _xmppService.lifecycleEpoch == epoch,
    );
    final task = _runAfterRefreshLoadingTick(
      () => report.run(action, emitFailure: _xmppService.emitXmppOperation),
    );
    _syncTask = (result: task, report: report);

    try {
      final outcome = await task;
      if (!report.isSessionCurrent()) {
        emit(state.copyWith(refreshStatus: RequestStatus.none));
        return;
      }
      SafeLogging.traceRefresh(
        'pull end ms=${timer.elapsedMilliseconds} outcome=${outcome.name} '
        'features=${report.failures.keys.join(',')} '
        'linkedFailures=${report.failedLinkedAccounts.length}',
      );
      if (outcome.isFailure ||
          report.failures.isNotEmpty ||
          report.failedLinkedAccounts.isNotEmpty) {
        final homeFailure = switch (outcome) {
          _HomeRefreshOutcome.failure when report.ownsXmppFailure =>
            HomeRefreshFailure.email,
          _HomeRefreshOutcome.xmppFailure when report.ownsXmppFailure => null,
          _HomeRefreshOutcome.success => null,
          _ => outcome.visibleFailure,
        };
        SafeLogging.traceRefresh(
          'pull feedback home=${homeFailure?.name} stage=${report.stage?.name}',
        );
        emit(
          state.copyWith(
            refreshStatus: RequestStatus.failure,
            refreshFailure: homeFailure,
            xmppRefreshStage: report.stage,
            failedLinkedAccounts: List.unmodifiable(
              report.failedLinkedAccounts,
            ),
          ),
        );
        return;
      }
      emit(
        state.copyWith(
          refreshStatus: RequestStatus.success,
          refreshFailure: null,
          lastSyncedAt: DateTime.timestamp(),
        ),
      );
    } on Exception catch (error, stackTrace) {
      _log.fine('Home refresh failed.', error, stackTrace);
      emit(
        state.copyWith(
          refreshStatus: report.isSessionCurrent()
              ? RequestStatus.failure
              : RequestStatus.none,
          refreshFailure: report.isSessionCurrent()
              ? HomeRefreshFailure.xmpp
              : null,
        ),
      );
    } finally {
      if (identical(_syncTask?.result, task)) {
        _syncTask = null;
      }
    }
  }

  Future<void> _runSilentSync(
    Future<_HomeRefreshOutcome> Function() action,
  ) async {
    if (_syncTask != null) {
      return;
    }
    final pending = _silentSyncTask;
    if (pending != null) {
      await pending;
      return;
    }

    final task = _runSilentSyncTask(action);
    _silentSyncTask = task;

    try {
      await task;
    } finally {
      if (identical(_silentSyncTask, task)) {
        _silentSyncTask = null;
      }
    }
  }

  Future<_HomeRefreshOutcome> _runAfterRefreshLoadingTick(
    Future<_HomeRefreshOutcome> Function() action,
  ) async {
    await Future<void>.delayed(Duration.zero);
    return action();
  }

  Future<void> _runSilentSyncTask(
    Future<_HomeRefreshOutcome> Function() action,
  ) async {
    try {
      final outcome = await _runAfterRefreshLoadingTick(action);
      if (outcome.isFailure) {
        _log.fine('Background home refresh failed: $outcome.');
      }
    } on Exception catch (error, stackTrace) {
      _log.fine('Background home refresh failed.', error, stackTrace);
    }
  }

  void _onRefreshStatusCleared(
    HomeRefreshStatusCleared event,
    Emitter<HomeState> emit,
  ) {
    if (state.refreshStatus.isNone) {
      return;
    }
    emit(
      state.copyWith(refreshStatus: RequestStatus.none, refreshFailure: null),
    );
  }

  Future<void> _onEmailServiceChanged(
    HomeEmailServiceChanged event,
    Emitter<HomeState> emit,
  ) async {
    if (identical(event.emailService, _emailService)) {
      return;
    }
    _emailService = event.emailService;
    await _attachEmailSyncSubscription(event.emailService);
  }

  HomeSearchSlot? _resolveSearchSlot({HomeTab? tab, HomeSearchSlot? slot}) {
    if (slot != null) {
      return slot;
    }
    final targetTab = tab ?? state.activeTab;
    return HomeSearchSlot.forTab(targetTab);
  }

  void _emitSearchState(
    Emitter<HomeState> emit,
    HomeSearchSlot slot,
    TabSearchState searchState,
  ) {
    final mutable = Map<HomeSearchSlot, TabSearchState>.from(state.searchStates)
      ..[slot] = searchState;
    emit(
      state.copyWith(
        searchStates: Map<HomeSearchSlot, TabSearchState>.unmodifiable(mutable),
      ),
    );
  }

  @override
  Future<void> close() async {
    _acceptsRefreshRequests = false;
    _syncTask?.report.releaseFeedback();
    _emailService = null;
    await _reconcileEmailSyncSubscription();
    return super.close();
  }

  Future<void> _attachEmailSyncSubscription(EmailService? emailService) async {
    _emailService = emailService;
    await _reconcileEmailSyncSubscription();
  }

  Future<void> _reconcileEmailSyncSubscription() async {
    while (true) {
      final activeTask = _emailSyncSubscriptionTask;
      if (activeTask != null) {
        await activeTask;
        if (identical(_emailSyncSubscriptionService, _emailService)) {
          return;
        }
        continue;
      }

      final task = _runEmailSyncSubscriptionReconcile();
      _emailSyncSubscriptionTask = task;
      try {
        await task;
      } finally {
        if (identical(_emailSyncSubscriptionTask, task)) {
          _emailSyncSubscriptionTask = null;
        }
      }
      if (identical(_emailSyncSubscriptionService, _emailService)) {
        return;
      }
    }
  }

  Future<void> _runEmailSyncSubscriptionReconcile() async {
    final existingSubscription = _emailSyncSubscription;
    _emailSyncSubscription = null;
    _emailSyncSubscriptionService = null;
    await existingSubscription?.cancel();

    final emailService = _emailService;
    if (emailService == null) {
      return;
    }

    final subscription = emailService.readyTransitionStream.listen((_) {
      if (!identical(_emailSyncSubscriptionService, emailService)) {
        return;
      }
      _runEmailReconnectSync();
    });
    if (!identical(_emailService, emailService)) {
      await subscription.cancel();
      return;
    }

    _emailSyncSubscription = subscription;
    _emailSyncSubscriptionService = emailService;

    if (identical(_emailService, emailService) &&
        identical(_emailSyncSubscriptionService, emailService) &&
        emailService.syncState.status == EmailSyncStatus.ready) {
      await _runEmailReconnectSync();
    }
  }

  Future<void> _runEmailReconnectSync() async {
    if (_syncTask != null || _silentSyncTask != null) {
      return;
    }
    add(const _HomeEmailUnreadRefreshRequested());
  }

  Future<_HomeRefreshOutcome> _runRefreshGesture() async {
    final outcomes = await Future.wait([
      _measureRefreshTarget('email', _runEmailSessionSync),
      _measureRefreshTarget('principal-xmpp', _runXmppSessionSync),
      _measureRefreshTarget('linked-xmpp', _runLinkedXmppSessionSync),
    ]);
    final emailOutcome = outcomes.first;
    final xmppOutcome = outcomes[1];

    if (xmppOutcome.isFailure && emailOutcome.isFailure) {
      return _HomeRefreshOutcome.failure;
    }
    if (xmppOutcome.isFailure) {
      return _HomeRefreshOutcome.xmppFailure;
    }
    if (emailOutcome.isFailure) {
      return _HomeRefreshOutcome.emailFailure;
    }
    return _HomeRefreshOutcome.success;
  }

  Future<_HomeRefreshTargetOutcome> _measureRefreshTarget(
    String target,
    Future<_HomeRefreshTargetOutcome> Function() sync,
  ) async {
    if (!SafeLogging.refreshDiagnosticsEnabled) return sync();
    final timer = Stopwatch()..start();
    var outcome = 'exception';
    try {
      final result = await sync();
      outcome = result.name;
      return result;
    } finally {
      SafeLogging.traceRefresh(
        'pull target=$target ms=${timer.elapsedMilliseconds} outcome=$outcome',
      );
    }
  }

  Future<_HomeRefreshTargetOutcome> _runLinkedXmppSessionSync() async {
    final refresh = _refreshLinkedXmpp;
    if (refresh == null) return _HomeRefreshTargetOutcome.skipped;
    final failed = await refresh();
    XmppManualRefreshReport.current?.failedLinkedAccounts.addAll(failed);
    return failed.isEmpty
        ? _HomeRefreshTargetOutcome.success
        : _HomeRefreshTargetOutcome.failure;
  }

  Future<_HomeRefreshTargetOutcome> _runEmailSessionSync() async {
    final jid = _xmppService.myJid;
    final epoch = _xmppService.lifecycleEpoch;
    await _silentSyncTask;
    final emailService = _emailService;
    if (emailService == null) {
      return _HomeRefreshTargetOutcome.skipped;
    }
    bool isCurrent() =>
        _xmppService.lifecycleEpoch == epoch &&
        identical(_emailService, emailService);
    if (jid == null || !isCurrent()) {
      return _HomeRefreshTargetOutcome.failure;
    }
    try {
      final recoverSetup = _recoverEmailSetup;
      if (recoverSetup != null &&
          !await emailService.canReconnectConfiguredSession(jid: jid)) {
        if (!isCurrent() || !await recoverSetup(jid)) {
          return _HomeRefreshTargetOutcome.failure;
        }
      }
      if (!isCurrent()) {
        return _HomeRefreshTargetOutcome.failure;
      }
      final didSync = await emailService.syncSessionState(jid: jid);
      return didSync
          ? _HomeRefreshTargetOutcome.success
          : _HomeRefreshTargetOutcome.failure;
    } on Exception catch (error, trace) {
      _log.fine('Email refresh failed.', error, trace);
      return _HomeRefreshTargetOutcome.failure;
    }
  }

  Future<_HomeRefreshTargetOutcome> _runXmppSessionSync() async {
    if (!_xmppService.hasConnectionSettings) {
      return _HomeRefreshTargetOutcome.skipped;
    }
    try {
      final didSync = await _xmppService.syncSessionState();
      return didSync
          ? _HomeRefreshTargetOutcome.success
          : _HomeRefreshTargetOutcome.failure;
    } on Exception catch (error, trace) {
      _log.fine('XMPP refresh failed.', error, trace);
      return _HomeRefreshTargetOutcome.failure;
    }
  }

  Future<_HomeRefreshOutcome> _runEmailUnreadRefreshGesture() async {
    final emailService = _emailService;
    if (emailService == null) {
      return _HomeRefreshOutcome.success;
    }
    final didRefresh = await emailService.refreshUnreadForHomeRefresh();
    return didRefresh
        ? _HomeRefreshOutcome.success
        : _HomeRefreshOutcome.emailFailure;
  }
}
