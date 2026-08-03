// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:convert';

import 'package:axichat/src/service_advisory/service_advisory_service.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

part 'service_advisory_state.dart';

enum ServiceAdvisoryPlacement {
  hidden,
  login,
  app;

  bool get showsScheduledMaintenance => this == ServiceAdvisoryPlacement.app;
}

enum ServiceAdvisoryActivity { foreground, background }

class ServiceAdvisoryCubit extends Cubit<ServiceAdvisoryState> {
  ServiceAdvisoryCubit({
    required ServiceAdvisoryService service,
    ServiceAdvisoryActivity initialActivity =
        ServiceAdvisoryActivity.foreground,
    DateTime Function()? nowProvider,
    Duration? loginPollInterval,
    Duration? quietPollInterval,
    Duration? scheduledPollInterval,
    Duration? activePollInterval,
  }) : _service = service,
       _nowProvider = nowProvider ?? DateTime.now,
       _loginPollInterval = loginPollInterval ?? const Duration(minutes: 5),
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
  final Duration _loginPollInterval;
  final Duration _quietPollInterval;
  final Duration _scheduledPollInterval;
  final Duration _activePollInterval;

  Timer? _pollTimer;
  Future<void>? _refreshInFlight;

  void setPlacement(ServiceAdvisoryPlacement placement) {
    if (state.placement == placement) return;
    _cancelPollTimer();
    emit(
      state.copyWith(
        placement: placement,
        confirmedAdvisories: placement == ServiceAdvisoryPlacement.hidden
            ? const <ServiceAdvisory>[]
            : null,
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
      state.activity == ServiceAdvisoryActivity.foreground &&
      state.placement != ServiceAdvisoryPlacement.hidden;

  void _startRefresh() {
    if (!_canPoll || _refreshInFlight != null) return;
    _cancelPollTimer();
    _refreshInFlight = _refresh();
  }

  Future<void> _refresh() async {
    try {
      final advisories = await _service.fetchAdvisories();
      if (!_canPoll) return;
      final evaluatedAt = _nowProvider().toUtc();
      if (advisories == null) {
        emit(
          state.copyWith(latestFetchSucceeded: false, evaluatedAt: evaluatedAt),
        );
        return;
      }
      final nextState = state.copyWith(
        confirmedAdvisories: advisories,
        latestFetchSucceeded: true,
        evaluatedAt: evaluatedAt,
      );
      emit(
        nextState.visibleAdvisories.isEmpty
            ? nextState.copyWith(clearDismissedFingerprint: true)
            : nextState,
      );
    } finally {
      _refreshInFlight = null;
      _scheduleNextRefresh();
    }
  }

  void _scheduleNextRefresh() {
    _cancelPollTimer();
    if (!_canPoll) return;
    final now = _nowProvider().toUtc();
    var delay = state.placement == ServiceAdvisoryPlacement.login
        ? _loginPollInterval
        : _quietPollInterval;
    DateTime? boundary;
    var hasScheduled = false;
    var hasActive = false;
    for (final advisory in state.confirmedAdvisories) {
      final phase = advisory.phaseAt(now);
      if (phase == ServiceAdvisoryPhase.active) {
        hasActive = true;
        final end = advisory.endsAt;
        if (end != null && (boundary == null || end.isBefore(boundary))) {
          boundary = end;
        }
      } else if (phase == ServiceAdvisoryPhase.scheduled) {
        hasScheduled = true;
        if (boundary == null || advisory.startsAt.isBefore(boundary)) {
          boundary = advisory.startsAt;
        }
      }
    }
    if (hasActive) {
      delay = _activePollInterval;
    } else if (hasScheduled &&
        state.placement == ServiceAdvisoryPlacement.app) {
      delay = _scheduledPollInterval;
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
    _cancelPollTimer();
    try {
      await _refreshInFlight;
    } finally {
      _cancelPollTimer();
      await super.close();
    }
  }
}
