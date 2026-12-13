// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/common/hosted_endpoint_config.dart';
import 'package:axichat/src/storage/credential_store.dart';
import 'package:crypto/crypto.dart';
import 'package:equatable/equatable.dart';
import 'package:hive_ce/hive.dart' show HiveError;
import 'package:http/http.dart' as http;
import 'package:flutter/services.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart' show Storage;
import 'package:logging/logging.dart';

enum HostedRefreshFailure {
  credentialsRequired,
  authentication,
  invalidRequest,
  billingUnavailable,
  rateLimited,
  temporary,
  invalidResponse,
}

final class HostedEntitlement extends Equatable {
  const HostedEntitlement({
    required this.customerId,
    required this.externalSending,
    required this.expiresAt,
    required this.billingSynced,
    required this.entitlements,
    this.accessPolicy,
    this.planName,
    this.purchaseAvailable = false,
  });

  final String customerId;
  final bool externalSending;
  final DateTime? expiresAt;
  final bool billingSynced;
  final List<String> entitlements;
  final String? accessPolicy;
  final String? planName;
  final bool purchaseAvailable;

  bool get isIncluded => accessPolicy == 'included';

  bool get billingSyncPending => !isIncluded && !billingSynced;

  bool allowsExternalSending(DateTime now) =>
      externalSending &&
      (isIncluded || (expiresAt != null && now.isBefore(expiresAt!)));

  factory HostedEntitlement.fromJson(Object? value) {
    if (value
        case {
          'customer_id': final String customerId,
          'external_sending': final bool externalSending,
          'access_expires_at': final int seconds,
          'billing_synced': final bool billingSynced,
          'entitlements': final Object? entitlements,
        }
        when customerId.trim().isNotEmpty &&
            seconds >= 0 &&
            seconds <= 8640000000000) {
      if (entitlements != null &&
          (entitlements is! List ||
              entitlements.any((item) => item is! String))) {
        throw const FormatException('Invalid entitlement list.');
      }
      return HostedEntitlement(
        accessPolicy: switch (value['access_policy']) {
          final String policy => policy,
          _ => null,
        },
        purchaseAvailable:
            value['billing_action'] == 'purchase' &&
            value['subscription_management_required'] == false,
        planName: switch (value['plan_name']) {
          final String name when name.trim().isNotEmpty => name.trim(),
          _ => null,
        },
        customerId: customerId,
        externalSending: externalSending,
        expiresAt: seconds == 0
            ? null
            : DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true),
        billingSynced: billingSynced,
        entitlements: List<String>.unmodifiable(
          entitlements == null
              ? const <String>[]
              : (entitlements as List).cast<String>(),
        ),
      );
    }
    throw const FormatException('Invalid billing identity response.');
  }

  Map<String, Object?> toJson() => {
    'customer_id': customerId,
    'external_sending': externalSending,
    'access_expires_at': expiresAt == null
        ? 0
        : expiresAt!.millisecondsSinceEpoch ~/ 1000,
    'billing_synced': billingSynced,
    if (accessPolicy != null) 'access_policy': accessPolicy,
    if (purchaseAvailable) ...{
      'billing_action': 'purchase',
      'subscription_management_required': false,
    },
    if (planName != null) 'plan_name': planName,
    'entitlements': entitlements,
  };

  @override
  List<Object?> get props => [
    customerId,
    externalSending,
    expiresAt,
    billingSynced,
    accessPolicy,
    entitlements,
    planName,
    purchaseAvailable,
  ];
}

final class HostedSendingGrant {
  const HostedSendingGrant.untilDenied() : expiresAt = null;

  const HostedSendingGrant.expiring(DateTime this.expiresAt);

  final DateTime? expiresAt;

  bool allowsSubmissionAt(DateTime now) {
    final deadline = expiresAt;
    return deadline == null || now.isBefore(deadline);
  }
}

final class HostedAccountSnapshot extends Equatable {
  const HostedAccountSnapshot({
    this.accountJid,
    this.entitlement,
    this.failure,
    this.refreshing = false,
    this.retryAt,
    this.evaluatedAt,
  });

  final String? accountJid;
  final HostedEntitlement? entitlement;
  final HostedRefreshFailure? failure;
  final bool refreshing;
  final DateTime? retryAt;
  final DateTime? evaluatedAt;

  bool? get externalSendingAllowed {
    final instant = evaluatedAt;
    if (instant == null) return null;
    return entitlement?.allowsExternalSending(instant);
  }

  @override
  List<Object?> get props => [
    accountJid,
    entitlement,
    failure,
    refreshing,
    retryAt,
    evaluatedAt,
  ];
}

class HostedAccountService {
  HostedAccountService({
    required http.Client httpClient,
    required CredentialStore credentialStore,
    required Storage denialStorage,
    required this.environment,
    Duration requestTimeout = const Duration(seconds: 30),
    DateTime Function()? now,
  }) : _httpClient = httpClient,
       _credentialStore = credentialStore,
       _denialStorage = denialStorage,
       _requestTimeout = requestTimeout,
       _now = now ?? DateTime.now;

  final http.Client _httpClient;
  final CredentialStore _credentialStore;
  final Storage _denialStorage;
  final _log = Logger('HostedAccountService');
  final _latestDecisions = <String, HostedEntitlement>{};
  final HostedEnvironment environment;
  final Duration _requestTimeout;
  final DateTime Function() _now;
  final AsyncQueue _grantStorage = AsyncQueue();
  final AsyncQueue _denialWrites = AsyncQueue();
  final _changes = StreamController<HostedAccountSnapshot>.broadcast(
    sync: true,
  );
  HostedAccountSnapshot _snapshot = const HostedAccountSnapshot();
  HostedAccountSnapshot get snapshot => _snapshot;

  bool get refreshRateLimited {
    final retryAt = snapshot.retryAt;
    return retryAt != null && _now().isBefore(retryAt);
  }

  Stream<HostedAccountSnapshot> get changes => _changes.stream;
  int _generation = 0;
  Future<({String password, String? xmppPassword})?> Function(
    String accountJid,
  )?
  _credentialSource;
  bool _persistGrant = false;
  Future<void>? _refresh;
  Future<void>? _restoring;
  Completer<void>? _abort;
  Timer? _accessTimer;
  Timer? _retryTimer;

  bool? externalSendingAllowedFor(String accountJid) {
    final principal = normalizedAccountJid(accountJid);
    if (principal == null) return null;
    if (!isHostedAccount(principal)) return true;
    if (principal != snapshot.accountJid) return null;
    return snapshot.entitlement?.allowsExternalSending(_now().toUtc());
  }

  Future<HostedSendingGrant?> externalSendingGrantFor(String accountJid) async {
    final principal = normalizedAccountJid(accountJid);
    if (principal == null ||
        principal != snapshot.accountJid ||
        !isHostedAccount(principal)) {
      return null;
    }
    if (snapshot.entitlement == null) {
      final generation = _generation;
      await refresh().timeout(const Duration(seconds: 2), onTimeout: () {});
      if (generation != _generation || principal != snapshot.accountJid) {
        return null;
      }
    }
    final entitlement = snapshot.entitlement;
    if (entitlement == null) return const HostedSendingGrant.untilDenied();
    if (!entitlement.allowsExternalSending(_now().toUtc())) return null;
    if (entitlement.isIncluded) return const HostedSendingGrant.untilDenied();
    return HostedSendingGrant.expiring(entitlement.expiresAt!);
  }

  static String? normalizedAccountJid(String? value) {
    final valid = validatedAccountAddress(value);
    final parsed = parseJid(valid);
    if (parsed == null) return null;
    return '${parsed.local.toLowerCase()}@${xmppDomainToAscii(parsed.domain)}';
  }

  static bool isHostedAccount(String? value) {
    final principal = normalizedAccountJid(value);
    if (principal == null) return false;
    return parseJid(principal)!.domain == 'axi.im';
  }

  RegisteredCredentialKey _grantKey(String accountJid) {
    final scope = sha256.convert(
      utf8.encode('${environment.apiBase}\u0000$accountJid'),
    );
    return CredentialStore.registerKey('hosted_entitlement_v1_$scope');
  }

  String _denialKey(RegisteredCredentialKey key) => '${key.value}.denied';

  Future<void> _clearSavedDenial(
    String principal,
    RegisteredCredentialKey key,
    HostedEntitlement? coveredDecision,
  ) => _denialWrites.run(() async {
    if (!identical(_latestDecisions[principal], coveredDecision)) return;
    try {
      await _denialStorage.delete(_denialKey(key));
      if (identical(_latestDecisions[principal], coveredDecision)) {
        _latestDecisions.remove(principal);
      }
    } on IOException {
      _log.warning('Could not clear the local sending denial.');
    } on HiveError {
      _log.warning('Could not clear the local sending denial.');
    }
  });

  Future<HostedEntitlement?> _readDecision(String principal) async {
    final pendingDecision = _latestDecisions[principal];
    if (pendingDecision != null) return pendingDecision;
    final key = _grantKey(principal);
    final denial = _denialStorage.read(_denialKey(key));
    if (denial != null) {
      final entitlement = HostedEntitlement.fromJson(denial);
      if (entitlement.externalSending) {
        throw const FormatException('Invalid saved denial.');
      }
      return entitlement;
    }
    final stored = await _grantStorage.run(
      () => _credentialStore.read(key: key),
    );
    if (_latestDecisions[principal] case final newerDecision?) {
      return newerDecision;
    }
    return stored == null
        ? null
        : HostedEntitlement.fromJson(jsonDecode(stored));
  }

  Future<void> _persistDecision(
    String principal,
    HostedEntitlement entitlement,
  ) async {
    final key = _grantKey(principal);
    final decision = entitlement.toJson();
    _latestDecisions[principal] = entitlement;
    Future<bool>? localDenial;
    if (!entitlement.externalSending) {
      final denialKey = _denialKey(key);
      localDenial = _denialWrites.run(() async {
        try {
          await _denialStorage.write(denialKey, decision);
          return _denialStorage.read(denialKey) != null;
        } on IOException {
          _log.warning('Could not persist the local sending denial.');
        } on HiveError {
          _log.warning('Could not persist the local sending denial.');
        }
        return false;
      });
    }
    final saved = await _grantStorage.run(() async {
      final written = await _credentialStore.write(
        key: key,
        value: jsonEncode(decision),
      );
      if (written || entitlement.externalSending) return written;
      return _credentialStore.delete(key: key);
    });
    if (saved && entitlement.externalSending) {
      await _clearSavedDenial(principal, key, entitlement);
    }
    if (localDenial != null && !await localDenial && !saved) {
      _log.warning(
        'The confirmed sending denial could only be kept in memory.',
      );
    }
  }

  Future<void> activate({
    required String accountJid,
    required bool persistGrant,
    String? password,
    String? xmppPassword,
    Future<({String password, String? xmppPassword})?> Function(
      String accountJid,
    )?
    credentialSource,
  }) async {
    deactivate();
    final principal = normalizedAccountJid(accountJid);
    if (principal == null) {
      throw const FormatException('Invalid hosted account identity.');
    }
    final generation = _generation;
    _persistGrant = persistGrant;
    if (isHostedAccount(principal)) _credentialSource = credentialSource;
    _publish(
      HostedAccountSnapshot(
        accountJid: principal,
        refreshing: isHostedAccount(principal),
      ),
    );
    if (!isHostedAccount(principal)) return;
    final restoring = _restoreGrant(
      principal: principal,
      generation: generation,
      persistGrant: persistGrant,
    );
    _restoring = restoring;
    try {
      await restoring;
    } finally {
      if (identical(_restoring, restoring)) _restoring = null;
    }
    if (generation == _generation) {
      await refresh(
        accountJid: principal,
        password: password,
        xmppPassword: xmppPassword,
      );
    }
  }

  Future<void> _restoreGrant({
    required String principal,
    required int generation,
    required bool persistGrant,
  }) async {
    if (persistGrant) {
      try {
        final stored = await _readDecision(
          principal,
        ).timeout(const Duration(seconds: 5));
        if (generation != _generation) return;
        if (stored != null && !stored.billingSyncPending) {
          _publish(
            HostedAccountSnapshot(
              accountJid: principal,
              entitlement: stored,
              refreshing: true,
            ),
          );
          _scheduleAccessCheck();
        }
      } on FormatException {
      } on TimeoutException {
      } on IOException {
        _log.warning('Could not read the local sending decision.');
      } on HiveError {
        _log.warning('Could not read the local sending decision.');
      }
    } else {
      await _clearRememberedDecision(principal);
    }
  }

  void deactivate() {
    _generation++;
    _abortRequest();
    _accessTimer?.cancel();
    _retryTimer?.cancel();
    _accessTimer = null;
    _retryTimer = null;
    _refresh = null;
    _restoring = null;
    _credentialSource = null;
    _persistGrant = false;
    _publish(const HostedAccountSnapshot());
  }

  Future<void> forget(String accountJid) async {
    final principal = normalizedAccountJid(accountJid);
    if (principal == null) {
      throw const FormatException('Invalid account identity.');
    }
    if (snapshot.accountJid == principal) deactivate();
    await _clearRememberedDecision(principal);
  }

  Future<void> _clearRememberedDecision(String principal) async {
    final key = _grantKey(principal);
    final earlierDecision = _latestDecisions[principal];
    try {
      await _grantStorage
          .run(() => _credentialStore.delete(key: key))
          .then((deleted) async {
            if (deleted) {
              await _clearSavedDenial(principal, key, earlierDecision);
            }
          })
          .timeout(const Duration(seconds: 5));
    } on TimeoutException {
    }
  }

  void accountPasswordChanged(String accountJid) {
    final principal = normalizedAccountJid(accountJid);
    if (principal == null ||
        principal != snapshot.accountJid ||
        !isHostedAccount(principal)) {
      return;
    }
    _generation++;
    _abortRequest();
    _refresh = null;
    _restoring = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    _publish(
      HostedAccountSnapshot(
        accountJid: principal,
        entitlement: snapshot.entitlement,
        retryAt: snapshot.retryAt,
      ),
    );
    _scheduleAccessCheck();
    if (snapshot.retryAt case final retryAt? when retryAt.isAfter(_now())) {
      _scheduleRetry(retryAt.difference(_now()), _generation);
    }
  }

  Future<void> refresh({
    String? accountJid,
    String? password,
    String? xmppPassword,
  }) {
    final principal = snapshot.accountJid;
    if ((password != null || xmppPassword != null || accountJid != null) &&
        (accountJid == null || normalizedAccountJid(accountJid) != principal)) {
      throw const FormatException(
        'Credentials do not belong to the active billing account.',
      );
    }
    if (principal == null || !isHostedAccount(principal)) {
      return Future<void>.value();
    }
    if (_restoring case final restoring?) {
      final generation = _generation;
      return () async {
        await restoring;
        if (generation == _generation) {
          await refresh(
            accountJid: accountJid,
            password: password,
            xmppPassword: xmppPassword,
          );
        }
      }();
    }
    if (_refresh case final pending?) return pending;
    if (refreshRateLimited) {
      return Future<void>.value();
    }
    _retryTimer?.cancel();
    _retryTimer = null;
    final generation = _generation;
    final completion = _fetch(
      principal,
      generation,
      password: password,
      xmppPassword: xmppPassword,
    );
    _refresh = completion;
    return completion.whenComplete(() {
      if (generation == _generation) _refresh = null;
    });
  }

  Future<void> _fetch(
    String accountJid,
    int generation, {
    String? password,
    String? xmppPassword,
  }) async {
    final abort = Completer<void>();
    _abort = abort;
    _publish(
      HostedAccountSnapshot(
        accountJid: accountJid,
        entitlement: snapshot.entitlement,
        refreshing: true,
      ),
    );
    try {
      ({String password, String? xmppPassword})? currentCredentials;
      final source = _credentialSource;
      if (source != null && (password == null || xmppPassword == null)) {
        try {
          currentCredentials = await Future.any([
            source(accountJid),
            abort.future.then<({String password, String? xmppPassword})?>(
              (_) => null,
            ),
          ]).timeout(const Duration(seconds: 5));
        } on TimeoutException {
        } on PlatformException {
        }
      }
      if (generation != _generation || abort.isCompleted) return;
      final String? requestPassword;
      if (password != null) {
        requestPassword = password;
      } else if (currentCredentials != null) {
        requestPassword = currentCredentials.password;
      } else {
        requestPassword = xmppPassword;
      }
      final requestXmppPassword =
          xmppPassword ?? currentCredentials?.xmppPassword;
      if (requestPassword == null || requestPassword.isEmpty) {
        _failed(HostedRefreshFailure.credentialsRequired);
        return;
      }
      final request =
          http.AbortableRequest(
              'POST',
              environment.apiBase.resolve('/api/billing/identity'),
              abortTrigger: abort.future,
            )
            ..followRedirects = false
            ..headers.addAll({
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            })
            ..body = jsonEncode({
              'username': parseJid(accountJid)!.local,
              'password': requestPassword,
              if (requestXmppPassword != null &&
                  requestXmppPassword != requestPassword)
                'xmpp_password': requestXmppPassword,
            });
      final work = () async {
        final streamed = await _httpClient.send(request);
        return http.Response.fromStream(streamed);
      }();
      final response =
          await Future.any<http.Response?>([
            work,
            abort.future.then<http.Response?>((_) => null),
          ]).timeout(
            _requestTimeout,
            onTimeout: () {
              if (!abort.isCompleted) abort.complete();
              return null;
            },
          );
      if (generation != _generation) return;
      if (response == null) {
        _failed(HostedRefreshFailure.temporary);
        return;
      }
      switch (response.statusCode) {
        case 200:
          final entitlement = HostedEntitlement.fromJson(
            jsonDecode(response.body),
          );
          final previous = snapshot.entitlement;
          if (entitlement.billingSyncPending) {
            _failed(HostedRefreshFailure.temporary);
            _scheduleRetry(const Duration(minutes: 1), generation);
            return;
          }
          if (previous != null &&
              previous.isIncluded &&
              previous.externalSending &&
              !entitlement.isIncluded &&
              entitlement.externalSending) {
            _publish(
              HostedAccountSnapshot(
                accountJid: accountJid,
                entitlement: previous,
              ),
            );
            final deadline = entitlement.expiresAt;
            final now = _now();
            _scheduleAccessCheck(
              refreshAt: deadline != null && deadline.isAfter(now)
                  ? deadline
                  : now.add(const Duration(minutes: 1)),
            );
            return;
          }
          final persistence = _persistGrant
              ? _persistDecision(accountJid, entitlement)
              : null;
          _publish(
            HostedAccountSnapshot(
              accountJid: accountJid,
              entitlement: entitlement,
            ),
          );
          _scheduleAccessCheck();
          await persistence?.timeout(const Duration(seconds: 5));
        case 400:
          _failed(HostedRefreshFailure.invalidRequest);
        case 401:
          _failed(HostedRefreshFailure.authentication);
        case 404:
          _failed(HostedRefreshFailure.billingUnavailable);
        case 429:
          final delay =
              httpRetryAfter(response.headers['retry-after'], _now()) ??
              const Duration(minutes: 1);
          _failed(HostedRefreshFailure.rateLimited, retryAt: _now().add(delay));
          _scheduleRetry(delay, generation);
        default:
          _failed(HostedRefreshFailure.temporary);
      }
    } on FormatException {
      if (generation == _generation) {
        _failed(HostedRefreshFailure.invalidResponse);
      }
    } on http.ClientException {
      if (generation == _generation) _failed(HostedRefreshFailure.temporary);
    } on IOException {
      if (generation == _generation) _failed(HostedRefreshFailure.temporary);
    } on TimeoutException {
      if (generation == _generation) _failed(HostedRefreshFailure.temporary);
    } finally {
      if (identical(_abort, abort)) _abort = null;
    }
  }

  void _failed(HostedRefreshFailure failure, {DateTime? retryAt}) {
    _publish(
      HostedAccountSnapshot(
        accountJid: snapshot.accountJid,
        entitlement: snapshot.entitlement,
        failure: failure,
        retryAt: retryAt,
      ),
    );
  }

  void _scheduleRetry(Duration delay, int generation) {
    _retryTimer?.cancel();
    _retryTimer = Timer(
      delay > Duration.zero ? delay : const Duration(seconds: 1),
      () {
        if (generation == _generation) unawaited(refresh());
      },
    );
  }

  void _scheduleAccessCheck({DateTime? refreshAt}) {
    _accessTimer?.cancel();
    final entitlement = snapshot.entitlement;
    final deadline = refreshAt ?? entitlement?.expiresAt;
    final now = _now();
    if (entitlement == null ||
        !entitlement.externalSending ||
        deadline == null ||
        !deadline.isAfter(now)) {
      return;
    }
    final generation = _generation;
    _accessTimer = Timer(deadline.difference(now), () {
      if (generation != _generation) return;
      if (!entitlement.isIncluded) _publish(snapshot);
      unawaited(refresh());
    });
  }

  void _abortRequest() {
    final abort = _abort;
    if (abort != null && !abort.isCompleted) abort.complete();
    _abort = null;
  }

  void _publish(HostedAccountSnapshot value) {
    _snapshot = HostedAccountSnapshot(
      accountJid: value.accountJid,
      entitlement: value.entitlement,
      failure: value.failure,
      refreshing: value.refreshing,
      retryAt: value.retryAt,
      evaluatedAt: _now().toUtc(),
    );
    _changes.add(_snapshot);
  }

  Future<void> dispose() async {
    deactivate();
    await _changes.close();
  }
}
