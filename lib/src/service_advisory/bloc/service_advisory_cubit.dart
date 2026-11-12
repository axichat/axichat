// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:convert';

import 'package:axichat/src/service_advisory/service_advisory_service.dart';
import 'package:axichat/src/hosted_account/hosted_account_service.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

part 'service_advisory_state.dart';

enum ServiceAdvisoryPlacement {
  hidden,
  login,
  app;

  bool get showsScheduledMaintenance => this != ServiceAdvisoryPlacement.hidden;
}

enum ServiceAdvisoryActivity { foreground, background }

class ServiceAdvisoryCubit extends Cubit<ServiceAdvisoryState> {
  ServiceAdvisoryCubit({
    required ServiceAdvisoryService service,
    ServiceAdvisoryActivity initialActivity =
        ServiceAdvisoryActivity.foreground,
    DateTime Function()? nowProvider,
    Duration? quietPollInterval,
    Duration? scheduledPollInterval,
    Duration? activePollInterval,
  }) : _service = service,
       _nowProvider = nowProvider ?? DateTime.now,
       _quietPollInterval = quietPollInterval ?? const Duration(hours: 1),
       _scheduledPollInterval =
           scheduledPollInterval ?? const Duration(minutes: 15),
       _activePollInterval = activePollInterval ?? const Duration(seconds: 30),
       super(
         ServiceAdvisoryState(
           activity: initialActivity,
           evaluatedAt: (nowProvider ?? DateTime.now)().toUtc(),
         ),
       );

  final ServiceAdvisoryService _service;
  final DateTime Function() _nowProvider;
  final Duration _quietPollInterval;
  final Duration _scheduledPollInterval;
  final Duration _activePollInterval;

  Timer? _pollTimer;
  Future<void>? _refreshInFlight;
  int _generation = 0;
  String? _accountJid;

  void setAccount(String? accountJid) {
    accountJid = HostedAccountService.normalizedAccountJid(accountJid);
    if (accountJid == _accountJid) return;
    _accountJid = accountJid;
    _generation++;
    _service.cancelRequests();
    _refreshInFlight = null;
    _cancelPollTimer();
    emit(
      state.copyWith(clearConfirmedAdvisory: true, latestFetchSucceeded: false),
    );
    _startRefresh();
  }

  void setPlacement(ServiceAdvisoryPlacement placement) {
    if (state.placement == placement) return;
    _cancelPollTimer();
    if (placement == ServiceAdvisoryPlacement.hidden) {
      _generation++;
      _service.cancelRequests();
      _refreshInFlight = null;
    }
    emit(
      state.copyWith(
        placement: placement,
        clearConfirmedAdvisory: placement == ServiceAdvisoryPlacement.hidden,
        latestFetchSucceeded: placement == ServiceAdvisoryPlacement.hidden
            ? false
            : null,
        evaluatedAt: _nowProvider().toUtc(),
      ),
    );
    _startRefresh();
  }

  void foregrounded() {
    if (state.activity == ServiceAdvisoryActivity.foreground) return;
    emit(
      state.copyWith(
        activity: ServiceAdvisoryActivity.foreground,
        evaluatedAt: _nowProvider().toUtc(),
      ),
    );
    _startRefresh();
  }

  void backgrounded() {
    if (state.activity == ServiceAdvisoryActivity.background) return;
    _cancelPollTimer();
    emit(state.copyWith(activity: ServiceAdvisoryActivity.background));
  }

  void connectionFailed() {
    if (state.placement != ServiceAdvisoryPlacement.app) return;
    _startRefresh();
  }

  void dismiss() {
    final fingerprint = state.visibleFingerprint;
    if (fingerprint == null || fingerprint == state.dismissedFingerprint) {
      return;
    }
    emit(state.copyWith(dismissedFingerprint: fingerprint));
  }

  bool get _canPoll =>
      HostedAccountService.isHostedAccount(_accountJid) &&
      state.activity == ServiceAdvisoryActivity.foreground &&
      state.placement != ServiceAdvisoryPlacement.hidden;

  void _startRefresh() {
    if (!_canPoll || _refreshInFlight != null) return;
    _cancelPollTimer();
    _refreshInFlight = _refresh();
  }

  Future<void> _refresh() async {
    final generation = _generation;
    try {
      final advisories = await _service.fetchAdvisories();
      if (!_canPoll || generation != _generation) return;
      final evaluatedAt = _nowProvider().toUtc();
      if (advisories == null) {
        emit(
          state.copyWith(latestFetchSucceeded: false, evaluatedAt: evaluatedAt),
        );
        return;
      }
      final confirmedAdvisory = _selectAdvisory(advisories, evaluatedAt);
      final nextState = state.copyWith(
        confirmedAdvisory: confirmedAdvisory,
        clearConfirmedAdvisory: confirmedAdvisory == null,
        latestFetchSucceeded: true,
        evaluatedAt: evaluatedAt,
      );
      emit(
        nextState.visibleAdvisory == null
            ? nextState.copyWith(clearDismissedFingerprint: true)
            : nextState,
      );
    } finally {
      if (generation == _generation) {
        _refreshInFlight = null;
        _scheduleNextRefresh();
      }
    }
  }

  ServiceAdvisory? _selectAdvisory(
    List<ServiceAdvisory> advisories,
    DateTime evaluatedAt,
  ) {
    ServiceAdvisory? active;
    ServiceAdvisory? scheduled;
    for (final advisory in advisories) {
      switch (advisory.phaseAt(evaluatedAt)) {
        case ServiceAdvisoryPhase.active:
          if (active == null || _compareAdvisories(advisory, active) < 0) {
            active = advisory;
          }
        case ServiceAdvisoryPhase.scheduled
            when advisory.kind == ServiceAdvisoryKind.maintenance:
          if (scheduled == null ||
              _compareAdvisories(advisory, scheduled) < 0) {
            scheduled = advisory;
          }
        case ServiceAdvisoryPhase.scheduled || null:
          break;
      }
    }
    return active ?? scheduled;
  }

  int _compareAdvisories(ServiceAdvisory left, ServiceAdvisory right) {
    final severityComparison = right.severity.index.compareTo(
      left.severity.index,
    );
    if (severityComparison != 0) return severityComparison;
    final startComparison = left.startsAt.compareTo(right.startsAt);
    return startComparison != 0 ? startComparison : left.id.compareTo(right.id);
  }

  void _scheduleNextRefresh() {
    _cancelPollTimer();
    if (!_canPoll) return;
    final now = _nowProvider().toUtc();
    var delay = _quietPollInterval;
    DateTime? boundary;
    final advisory = state.confirmedAdvisory;
    switch (advisory?.phaseAt(now)) {
      case ServiceAdvisoryPhase.active:
        delay = _activePollInterval;
        boundary = advisory?.endsAt;
      case ServiceAdvisoryPhase.scheduled:
        delay = _scheduledPollInterval;
        boundary = advisory?.startsAt;
      case null:
        break;
    }
    final boundaryDelay = boundary?.difference(now);
    if (boundaryDelay != null &&
        boundaryDelay > Duration.zero &&
        boundaryDelay < delay) {
      delay = boundaryDelay;
    }
    _pollTimer = Timer(delay, _handleTimer);
  }

  void _handleTimer() {
    _pollTimer = null;
    if (!_canPoll) return;
    emit(state.copyWith(evaluatedAt: _nowProvider().toUtc()));
    _startRefresh();
  }

  void _cancelPollTimer() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  @override
  Future<void> close() async {
    _generation++;
    _service.cancelRequests();
    _cancelPollTimer();
    try {
      await _refreshInFlight;
    } finally {
      _cancelPollTimer();
      await super.close();
    }
  }
}
