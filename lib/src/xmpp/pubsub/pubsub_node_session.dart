// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:moxxmpp/moxxmpp.dart' as mox;

final class PubSubNodeSession {
  DateTime? _lastEnsureAttempt;
  bool _ensureInFlight = false;
  bool _ensurePending = false;
  bool _nodeReady = false;
  bool _nodeUsableWithoutConfig = false;
  mox.SubscriptionState _subscriptionState = mox.SubscriptionState.none;
  int _subscriptionRevision = 0;
  Completer<void>? _ensureCompleter;
  Completer<void>? _subscribeCompleter;

  bool get configurationConfirmed => _nodeReady;
  bool get nodeReady => _nodeReady || _nodeUsableWithoutConfig;
  bool get subscriptionReady => subscriptionState.canReceiveEvents();
  mox.SubscriptionState get subscriptionState => _subscriptionState;
  int get subscriptionRevision => _subscriptionRevision;
  set subscriptionState(mox.SubscriptionState state) {
    _subscriptionState = state;
    _subscriptionRevision++;
  }

  bool get ensureInFlight => _ensureInFlight;
  Future<void>? get activeEnsure => _ensureCompleter?.future;
  Future<void>? get activeSubscribe => _subscribeCompleter?.future;

  bool shouldAttemptEnsure(Duration backoff) {
    if (_ensureInFlight || nodeReady) {
      return false;
    }
    final lastAttempt = _lastEnsureAttempt;
    if (lastAttempt == null) {
      return true;
    }
    return DateTime.timestamp().difference(lastAttempt) >= backoff;
  }

  Completer<void> beginEnsure() {
    final completer = Completer<void>();
    _ensureCompleter = completer;
    _ensureInFlight = true;
    _lastEnsureAttempt = DateTime.timestamp();
    return completer;
  }

  void completeEnsure(Completer<void> completer) {
    _ensureInFlight = false;
    _ensureCompleter = null;
    if (!completer.isCompleted) {
      completer.complete();
    }
  }

  bool takePendingRetry() {
    final shouldRetry = _ensurePending && !nodeReady;
    _ensurePending = false;
    return shouldRetry;
  }

  Completer<void> beginSubscribe() {
    final completer = Completer<void>();
    _subscribeCompleter = completer;
    return completer;
  }

  void finishSubscribe(Completer<void> completer) {
    _subscribeCompleter = null;
    if (!completer.isCompleted) {
      completer.complete();
    }
  }

  void markNodeReady() {
    _nodeReady = true;
    _nodeUsableWithoutConfig = false;
  }

  void markNodeUsableWithoutConfig() {
    _nodeUsableWithoutConfig = true;
  }

  void markSubscriptionReady() {
    subscriptionState = mox.SubscriptionState.subscribed;
  }

  void markSubscriptionStale() {
    subscriptionState = mox.SubscriptionState.none;
  }

  void resetForNodeRebuild() {
    _nodeReady = false;
    _nodeUsableWithoutConfig = false;
    markSubscriptionStale();
    _lastEnsureAttempt = null;
    _ensurePending = true;
  }
}
