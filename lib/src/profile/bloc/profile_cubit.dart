// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/common/hosted_endpoint_config.dart';
import 'package:axichat/src/hosted_account/hosted_account_service.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';

part 'profile_cubit.freezed.dart';
part 'profile_state.dart';

extension HostedRefreshFailureText on HostedRefreshFailure {
  String resolve(AppLocalizations l10n) => switch (this) {
    HostedRefreshFailure.credentialsRequired =>
      l10n.hostedAccessCredentialsRequired,
    HostedRefreshFailure.authentication =>
      l10n.hostedAccessAuthenticationFailed,
    HostedRefreshFailure.invalidRequest ||
    HostedRefreshFailure.invalidResponse => l10n.hostedAccessInvalidResponse,
    HostedRefreshFailure.billingUnavailable =>
      l10n.hostedAccessBillingUnavailable,
    HostedRefreshFailure.rateLimited => l10n.hostedAccessRateLimited,
    HostedRefreshFailure.temporary => l10n.hostedAccessTemporaryFailure,
  };
}

extension HostedAccountSnapshotText on HostedAccountSnapshot {
  String statusLabel(AppLocalizations l10n) {
    if (accountJid != null &&
        !HostedAccountService.isHostedAccount(accountJid)) {
      return l10n.hostedAccessSelfHosted;
    }
    return switch (externalSendingAllowed) {
      true => l10n.hostedAccessAllowed,
      false => l10n.hostedAccessRestricted,
      null => l10n.hostedAccessUnknown,
    };
  }
}

extension ProfileAccountPolicy on ProfileState {
  bool get usesHostedPolicy => HostedAccountService.isHostedAccount(jid);

  String? currentPlanLabel(AppLocalizations l10n) {
    if (!usesHostedPolicy ||
        hostedAccount.accountJid !=
            HostedAccountService.normalizedAccountJid(jid)) {
      return null;
    }
    final grant = hostedAccount.entitlement;
    if (grant == null) return null;
    if (grant.planName case final name?) return name;
    if (!grant.billingSynced) return null;
    return switch (hostedAccount.externalSendingAllowed) {
      true => l10n.settingsPlanPro,
      false when !grant.externalSending && grant.purchaseAvailable =>
        l10n.settingsPlanFree,
      _ => null,
    };
  }
}

class ProfileCubit extends Cubit<ProfileState> {
  static final _log = Logger('ProfileCubit');

  ProfileCubit({
    required XmppService xmppService,
    OmemoService? omemoService,
    http.Client? httpClient,
    HostedAccountService? hostedAccountService,
    DateTime Function()? now,
  }) : _xmppService = xmppService,
       _httpClient = httpClient,
       _hostedAccountService = hostedAccountService,
       _now = now ?? DateTime.now,
       _omemoService = omemoService,
       super(
         ProfileState(
           jid: xmppService.myJid ?? '',
           resource: xmppService.resource ?? '',
           username: xmppService.username ?? '',
           avatarHydrating: xmppService.selfAvatarHydrating,
           avatarPath: xmppService.cachedSelfAvatar?.path,
           avatarHash: xmppService.cachedSelfAvatar?.hash,
           hostedAccount:
               hostedAccountService?.snapshot ?? const HostedAccountSnapshot(),
         ),
       ) {
    _hostedAccountSubscription = hostedAccountService?.changes.listen((
      snapshot,
    ) {
      emit(state.copyWith(hostedAccount: snapshot));
    });
    _selfAvatarSubscription = _xmppService.selfAvatarStream.listen((avatar) {
      if (!_profileMatchesPrincipal) return;
      _avatarFuture = null;
      emit(
        state.copyWith(
          avatarPath: avatar?.path,
          avatarHash: avatar?.hash,
          avatarHydrating: _xmppService.selfAvatarHydrating,
        ),
      );
    });
    _selfAvatarHydratingSubscription = _xmppService.selfAvatarHydratingStream
        .listen((hydrating) {
          if (!_profileMatchesPrincipal) return;
          emit(state.copyWith(avatarHydrating: hydrating));
        });
    _storedConversationMessageCountSubscription = _xmppService
        .storedConversationMessageCountStream()
        .listen(
          (count) =>
              emit(state.copyWith(storedConversationMessageCount: count)),
        );
    unawaited(_hydrateStoredSelfAvatar());
    if (_omemoService != null) {
      unawaited(loadFingerprints());
    }
  }

  final XmppService _xmppService;
  final http.Client? _httpClient;
  final HostedAccountService? _hostedAccountService;
  final DateTime Function() _now;
  StreamSubscription<HostedAccountSnapshot>? _hostedAccountSubscription;
  Completer<void>? _githubStarsAbort;
  Timer? _githubStarsTimer;
  DateTime? _githubStarsRefreshAt;
  bool _profileVisible = false;

  void setProfileVisible(bool visible) {
    _profileVisible = visible;
    _scheduleGithubStars();
  }

  void _scheduleGithubStars() {
    _githubStarsTimer?.cancel();
    _githubStarsTimer = null;
    if (!_profileVisible ||
        !_profileMatchesPrincipal ||
        !HostedAccountService.isHostedAccount(state.jid) ||
        _githubStarsRequest != null) {
      return;
    }
    final refreshAt = _githubStarsRefreshAt;
    if (refreshAt == null || !refreshAt.isAfter(_now())) {
      unawaited(_refreshVisibleGithubStars());
    } else {
      _githubStarsTimer = Timer(
        refreshAt.difference(_now()),
        _scheduleGithubStars,
      );
    }
  }

  Future<void> _refreshVisibleGithubStars() async {
    final generation = _sessionGeneration;
    final result = await fetchGithubStars();
    if (generation != _sessionGeneration) return;
    final delay = result.retryAfter ?? const Duration(hours: 1);
    _githubStarsRefreshAt = _now().add(
      delay > Duration.zero ? delay : const Duration(seconds: 1),
    );
    if (result.count case final count?) {
      emit(state.copyWith(githubStarCount: count));
    }
    _scheduleGithubStars();
  }

  Future<HostedRefreshFailure?> refreshHostedAccess({
    String? password,
    String? xmppPassword,
  }) async {
    final service = _hostedAccountService;
    if (service == null ||
        !_profileMatchesPrincipal ||
        service.snapshot.accountJid !=
            HostedAccountService.normalizedAccountJid(state.jid)) {
      return null;
    }
    if (service.refreshRateLimited) return HostedRefreshFailure.rateLimited;
    await service.refresh(
      accountJid: state.jid,
      password: password,
      xmppPassword: xmppPassword,
    );
    return null;
  }

  Future<({int? count, Duration? retryAfter})>? _githubStarsRequest;
  final OmemoService? _omemoService;
  Future<Avatar?>? _avatarFuture;
  Future<OmemoFingerprint?>? _fingerprintFuture;
  int _sessionGeneration = 0;

  bool get _profileMatchesPrincipal =>
      state.jid.isNotEmpty && state.jid == _xmppService.myJid;

  void _invalidateProfileLoads() {
    _sessionGeneration++;
    _avatarFuture = null;
    _fingerprintFuture = null;
    _cancelGithubStars();
    _githubStarsRequest = null;
    _githubStarsTimer?.cancel();
    _githubStarsRefreshAt = null;
  }

  late final StreamSubscription<Avatar?> _selfAvatarSubscription;
  late final StreamSubscription<bool> _selfAvatarHydratingSubscription;
  late final StreamSubscription<int>
  _storedConversationMessageCountSubscription;

  @override
  Future<void> close() async {
    _invalidateProfileLoads();
    await _hostedAccountSubscription?.cancel();
    _cancelGithubStars();
    await Future.wait<void>([
      _selfAvatarSubscription.cancel(),
      _selfAvatarHydratingSubscription.cancel(),
      _storedConversationMessageCountSubscription.cancel(),
    ]);
    await _githubStarsRequest;
    return super.close();
  }

  Future<({int? count, Duration? retryAfter})> fetchGithubStars() {
    final generation = _sessionGeneration;
    return _githubStarsRequest ??= _fetchGithubStars().whenComplete(() {
      if (generation == _sessionGeneration) _githubStarsRequest = null;
    });
  }

  Future<({int? count, Duration? retryAfter})> _fetchGithubStars() async {
    final client = _httpClient;
    if (client == null ||
        !_profileMatchesPrincipal ||
        !HostedAccountService.isHostedAccount(state.jid)) {
      return (count: null, retryAfter: null);
    }
    final accountJid = state.jid;
    final generation = _sessionGeneration;
    final abort = Completer<void>();
    _githubStarsAbort = abort;
    try {
      final environment =
          _hostedAccountService?.environment ?? HostedEnvironment.current;
      final request =
          http.AbortableRequest(
              'GET',
              environment.apiBase.resolve('/api/github/stars'),
              abortTrigger: abort.future,
            )
            ..followRedirects = false
            ..headers['Accept'] = 'application/json';
      final work = () async {
        return http.Response.fromStream(await client.send(request));
      }();
      final response =
          await Future.any<http.Response?>([
            work,
            abort.future.then<http.Response?>((_) => null),
          ]).timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              if (!abort.isCompleted) abort.complete();
              return null;
            },
          );
      if (response == null ||
          generation != _sessionGeneration ||
          accountJid != _xmppService.myJid) {
        return (count: null, retryAfter: null);
      }
      if (response.statusCode == 503 || response.statusCode == 429) {
        return (
          count: null,
          retryAfter:
              httpRetryAfter(response.headers['retry-after'], _now()) ??
              (response.statusCode == 429 ? const Duration(minutes: 1) : null),
        );
      }
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded case {'stars': final int count} when count >= 0) {
          return (count: count, retryAfter: null);
        }
      }
    } on TimeoutException {
      return (count: null, retryAfter: null);
    } on http.ClientException {
      return (count: null, retryAfter: null);
    } on FormatException {
      return (count: null, retryAfter: null);
    } on IOException {
      return (count: null, retryAfter: null);
    } finally {
      if (identical(_githubStarsAbort, abort)) _githubStarsAbort = null;
    }
    return (count: null, retryAfter: null);
  }

  void _cancelGithubStars() {
    final abort = _githubStarsAbort;
    if (abort != null && !abort.isCompleted) abort.complete();
    _githubStarsAbort = null;
  }

  Future<void> loadFingerprints() async {
    if (_omemoService == null || !_profileMatchesPrincipal) return;
    final accountJid = state.jid;
    final generation = _sessionGeneration;
    final fingerprintFuture = _omemoService.getCurrentFingerprint();
    _fingerprintFuture = fingerprintFuture;
    try {
      final fingerprint = await fingerprintFuture;
      if (generation != _sessionGeneration ||
          !identical(_fingerprintFuture, fingerprintFuture) ||
          accountJid != _xmppService.myJid) {
        return;
      }
      emit(state.copyWith(fingerprint: fingerprint));
    } finally {
      if (generation == _sessionGeneration &&
          identical(_fingerprintFuture, fingerprintFuture)) {
        _fingerprintFuture = null;
      }
    }
  }

  Future<void> _hydrateStoredSelfAvatar() async {
    if (!_profileMatchesPrincipal) return;
    final accountJid = state.jid;
    final generation = _sessionGeneration;
    final avatarFuture = _xmppService.getOwnAvatar();
    _avatarFuture = avatarFuture;
    try {
      final avatar = await avatarFuture;
      if (generation != _sessionGeneration ||
          !identical(_avatarFuture, avatarFuture) ||
          accountJid != _xmppService.myJid) {
        return;
      }
      emit(
        state.copyWith(
          avatarPath: avatar?.path,
          avatarHash: avatar?.hash,
          avatarHydrating: _xmppService.selfAvatarHydrating,
        ),
      );
    } finally {
      if (generation == _sessionGeneration &&
          identical(_avatarFuture, avatarFuture)) {
        _avatarFuture = null;
      }
    }
  }

  void syncSessionIdentity() {
    final avatarFuture = _avatarFuture;
    final samePrincipalJid = state.jid == _xmppService.myJid;
    if (!samePrincipalJid) {
      _invalidateProfileLoads();
      _cancelGithubStars();
    }
    final cachedAvatar = _xmppService.cachedSelfAvatar;
    emit(
      state.copyWith(
        jid: _xmppService.myJid ?? '',
        resource: _xmppService.resource ?? '',
        username: _xmppService.username ?? '',
        avatarPath: cachedAvatar != null
            ? cachedAvatar.path
            : samePrincipalJid
            ? state.avatarPath
            : null,
        avatarHash: cachedAvatar != null
            ? cachedAvatar.hash
            : samePrincipalJid
            ? state.avatarHash
            : null,
        avatarHydrating: _xmppService.selfAvatarHydrating,
        fingerprint: samePrincipalJid ? state.fingerprint : null,
        githubStarCount: samePrincipalJid ? state.githubStarCount : null,
      ),
    );
    if (!samePrincipalJid || avatarFuture != null) {
      unawaited(_hydrateStoredSelfAvatar());
    }
    if (_omemoService != null) {
      unawaited(loadFingerprints());
    }
    _scheduleGithubStars();
  }

  void clearSessionIdentity() {
    _invalidateProfileLoads();
    emit(
      state.copyWith(
        jid: '',
        resource: '',
        username: '',
        avatarPath: null,
        avatarHash: null,
        avatarHydrating: false,
        fingerprint: null,
        githubStarCount: null,
        hostedAccount: const HostedAccountSnapshot(),
        storedConversationMessageCount: 0,
      ),
    );
  }

  Future<void> regenerateDevice() async {
    if (_omemoService == null) return;
    emit(state.copyWith(regenerating: true));
    await _omemoService.regenerateDevice();
    await loadFingerprints();
    emit(state.copyWith(regenerating: false));
  }

  Future<Uint8List?> resolveSafeAvatarBytes({required String path}) async {
    final avatarPath = path.trim();
    if (avatarPath.isEmpty) {
      return null;
    }
    final accountJid = _xmppService.myJid;
    final generation = _sessionGeneration;
    try {
      final bytes = await _xmppService.resolveSafeAvatarBytes(
        avatarPath: avatarPath,
      );
      if (generation != _sessionGeneration ||
          accountJid != _xmppService.myJid) {
        return null;
      }
      return bytes;
    } on XmppAbortedException {
      return null;
    } on XmppException catch (error, stackTrace) {
      _log.warning('Failed to load avatar bytes.', error, stackTrace);
      return null;
    } on FileSystemException catch (error, stackTrace) {
      _log.warning('Failed to load avatar bytes.', error, stackTrace);
      return null;
    }
  }

  Uint8List? cachedSafeAvatarBytes({required String path}) {
    final avatarPath = path.trim();
    if (avatarPath.isEmpty) {
      return null;
    }
    return _xmppService.cachedSafeAvatarBytes(avatarPath);
  }
}
