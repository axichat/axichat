// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/common/legal_urls.dart';
import 'package:http/http.dart' as http;
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';

part 'profile_cubit.freezed.dart';
part 'profile_state.dart';

class ProfileCubit extends Cubit<ProfileState> {
  static final _log = Logger('ProfileCubit');

  ProfileCubit({
    required XmppService xmppService,
    OmemoService? omemoService,
    http.Client? httpClient,
  }) : _xmppService = xmppService,
       _httpClient = httpClient,
       _omemoService = omemoService,
       super(
         ProfileState(
           jid: xmppService.myJid ?? '',
           resource: xmppService.resource ?? '',
           username: xmppService.username ?? '',
           avatarHydrating: xmppService.selfAvatarHydrating,
           avatarPath: xmppService.cachedSelfAvatar?.path,
           avatarHash: xmppService.cachedSelfAvatar?.hash,
         ),
       ) {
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
  }

  late final StreamSubscription<Avatar?> _selfAvatarSubscription;
  late final StreamSubscription<bool> _selfAvatarHydratingSubscription;
  late final StreamSubscription<int>
  _storedConversationMessageCountSubscription;

  @override
  Future<void> close() async {
    _invalidateProfileLoads();
    await Future.wait<void>([
      _selfAvatarSubscription.cancel(),
      _selfAvatarHydratingSubscription.cancel(),
      _storedConversationMessageCountSubscription.cancel(),
    ]);
    await _githubStarsRequest;
    return super.close();
  }

  Future<({int? count, Duration? retryAfter})> fetchGithubStars() =>
      _githubStarsRequest ??= _fetchGithubStars().whenComplete(() {
        _githubStarsRequest = null;
      });

  Future<({int? count, Duration? retryAfter})> _fetchGithubStars() async {
    final client = _httpClient;
    if (client == null) {
      return (count: null, retryAfter: null);
    }
    try {
      final response = await client
          .get(
            Uri.parse('$websiteBackendBaseUrl/api/github/stars'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 503) {
        final seconds = int.tryParse(response.headers['retry-after'] ?? '');
        return (
          count: null,
          retryAfter: seconds != null && seconds > 0
              ? Duration(seconds: seconds)
              : null,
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
    }
    return (count: null, retryAfter: null);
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
      ),
    );
    if (!samePrincipalJid || avatarFuture != null) {
      unawaited(_hydrateStoredSelfAvatar());
    }
    if (_omemoService != null) {
      unawaited(loadFingerprints());
    }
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
