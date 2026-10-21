// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/common/legal_urls.dart';
import 'package:http/http.dart' as http;
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'profile_cubit.freezed.dart';
part 'profile_state.dart';

class ProfileCubit extends Cubit<ProfileState> {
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
      emit(
        state.copyWith(
          avatarPath: avatar?.path,
          avatarHash: avatar?.hash,
          avatarHydrating: _xmppService.selfAvatarHydrating,
        ),
      );
    });
    _selfAvatarHydratingSubscription = _xmppService.selfAvatarHydratingStream
        .listen(
          (hydrating) => emit(state.copyWith(avatarHydrating: hydrating)),
        );
    _storedConversationMessageCountSubscription = _xmppService
        .storedConversationMessageCountStream()
        .listen(
          (count) =>
              emit(state.copyWith(storedConversationMessageCount: count)),
        );
    unawaited(_hydrateStoredSelfAvatar());
    if (_omemoService != null) {
      loadFingerprints();
    }
  }

  final XmppService _xmppService;
  final http.Client? _httpClient;
  Future<({int? count, Duration? retryAfter})>? _githubStarsRequest;
  final OmemoService? _omemoService;

  late final StreamSubscription<Avatar?> _selfAvatarSubscription;
  late final StreamSubscription<bool> _selfAvatarHydratingSubscription;
  late final StreamSubscription<int>
  _storedConversationMessageCountSubscription;

  @override
  Future<void> close() async {
    await _githubStarsRequest;
    await _selfAvatarSubscription.cancel();
    await _selfAvatarHydratingSubscription.cancel();
    await _storedConversationMessageCountSubscription.cancel();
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
    if (_omemoService == null) return;
    final fingerprint = await _omemoService.getCurrentFingerprint();
    emit(state.copyWith(fingerprint: fingerprint));
  }

  Future<void> _hydrateStoredSelfAvatar() async {
    final avatar = await _xmppService.getOwnAvatar();
    emit(
      state.copyWith(
        avatarPath: avatar?.path,
        avatarHash: avatar?.hash,
        avatarHydrating: _xmppService.selfAvatarHydrating,
      ),
    );
  }

  void syncSessionIdentity() {
    final cachedAvatar = _xmppService.cachedSelfAvatar;
    emit(
      state.copyWith(
        jid: _xmppService.myJid ?? '',
        resource: _xmppService.resource ?? '',
        username: _xmppService.username ?? '',
        avatarPath: cachedAvatar?.path ?? state.avatarPath,
        avatarHash: cachedAvatar?.hash ?? state.avatarHash,
        avatarHydrating: _xmppService.selfAvatarHydrating,
      ),
    );
    if (_omemoService != null) {
      unawaited(loadFingerprints());
    }
  }

  void clearSessionIdentity() {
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

  Future<Uint8List?> resolveSafeAvatarBytes({String? path}) {
    final avatarPath = path?.trim() ?? state.avatarPath?.trim();
    if (avatarPath == null || avatarPath.isEmpty) {
      return Future<Uint8List?>.value(null);
    }
    return _xmppService.resolveSafeAvatarBytes(avatarPath: avatarPath);
  }

  Uint8List? cachedSafeAvatarBytes({String? path}) {
    final avatarPath = path?.trim() ?? state.avatarPath?.trim();
    if (avatarPath == null || avatarPath.isEmpty) {
      return null;
    }
    return _xmppService.cachedSafeAvatarBytes(avatarPath);
  }
}
