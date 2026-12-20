// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

final class StaleScramCredentialError extends mox.SaslCredentialsExpiredError
    implements Exception {}

final class InvalidScramChallengeError extends mox.SaslScramError
    implements Exception {
  @override
  bool isRecoverable() => false;
}

class AxiScramNegotiator extends mox.SaslScramNegotiator {
  AxiScramNegotiator(int priority, mox.ScramHashType type)
    : super(priority, '', null, type);

  static const _maxEncodedLength = 8192;
  static const _maxSaltBytes = 1024;
  static const _minimumIterations = 4096;
  static const _maximumIterations = 1000000;
  static const _reserved = {'m', 'n', 'a', 'r', 'c', 's', 'i', 'p', 'v', 'e'};
  Mac? _expectedProof;

  @override
  void reset() {
    clientNonce = null;
    initialMessageNoGS2 = '';
    _expectedProof = null;
    super.reset();
  }

  static List<int> _decode(String input) {
    if (input.isEmpty || input.length > _maxEncodedLength) {
      throw InvalidScramChallengeError();
    }
    try {
      final bytes = base64Decode(input);
      if (base64Encode(bytes) != input) throw InvalidScramChallengeError();
      return bytes;
    } on FormatException {
      throw InvalidScramChallengeError();
    }
  }

  static Map<String, String> _fields(String encoded, String requiredKeys) {
    final bytes = _decode(encoded);
    if (bytes.first > 127) throw InvalidScramChallengeError();
    late final String message;
    try {
      message = utf8.decode(bytes);
    } on FormatException {
      throw InvalidScramChallengeError();
    }
    if (message.contains('\x00')) throw InvalidScramChallengeError();
    final fields = <String, String>{};
    for (final field in message.split(',')) {
      if (field.length < 3 || !RegExp(r'^[A-Za-z]=').hasMatch(field)) {
        throw InvalidScramChallengeError();
      }
      final key = field[0];
      if (fields.containsKey(key)) throw InvalidScramChallengeError();
      if (fields.length < requiredKeys.length) {
        if (key != requiredKeys[fields.length]) {
          throw InvalidScramChallengeError();
        }
      } else if (_reserved.contains(key)) {
        throw InvalidScramChallengeError();
      }
      fields[key] = field.substring(2);
    }
    if (fields.length < requiredKeys.length) throw InvalidScramChallengeError();
    return fields;
  }

  @override
  Future<String> calculateChallengeResponse(String base64Challenge) async {
    final fields = _fields(base64Challenge, 'rsi');
    final nonce = clientNonce;
    final combined = fields['r']!;
    final count = fields['i']!;
    if (nonce == null ||
        nonce.isEmpty ||
        !combined.startsWith(nonce) ||
        combined.length <= nonce.length ||
        !RegExp(r'^[\x21-\x2b\x2d-\x7e]+$').hasMatch(combined) ||
        !RegExp(r'^[1-9][0-9]{0,6}$').hasMatch(count)) {
      throw InvalidScramChallengeError();
    }
    final iterations = int.parse(count);
    if (iterations < _minimumIterations ||
        iterations > _maximumIterations ||
        _decode(fields['s']!).length > _maxSaltBytes) {
      throw InvalidScramChallengeError();
    }
    final response = await super.calculateChallengeResponse(base64Challenge);
    if (clientNonce != nonce) throw InvalidScramChallengeError();
    return response;
  }

  @override
  Future<List<int>> calculateServerSignature(
    String authMessage,
    List<int> serverKey,
  ) async {
    final signature = await super.calculateServerSignature(
      authMessage,
      serverKey,
    );
    if (clientNonce == null ||
        !authMessage.startsWith('$initialMessageNoGS2,r=$clientNonce')) {
      throw InvalidScramChallengeError();
    }
    _expectedProof = Mac(signature);
    return signature;
  }

  Future<mox.NegotiatorError?> _verifyServer(
    mox.XMLNode? data,
    String namespace,
  ) async {
    final expected = _expectedProof;
    _expectedProof = null;
    if (expected == null ||
        data == null ||
        data.children.isNotEmpty ||
        (data.xmlns != null && data.xmlns != namespace)) {
      return mox.InvalidServerSignatureError();
    }
    try {
      final fields = _fields(data.innerText(), 'v');
      if (expected != Mac(_decode(fields['v']!))) {
        return mox.InvalidServerSignatureError();
      }
    } on InvalidScramChallengeError {
      return mox.InvalidServerSignatureError();
    }
    return null;
  }

  @override
  Future<moxlib.Result<mox.NegotiatorState, mox.NegotiatorError>> negotiate(
    mox.XMLNode nonza,
  ) async {
    if (clientNonce == null && nonza.tag == 'stream:features') {
      return super.negotiate(nonza);
    }
    if (nonza.xmlns != mox.saslXmlns || clientNonce == null) {
      return moxlib.Result(InvalidScramChallengeError());
    }
    if (nonza.tag == 'success') {
      final error = await _verifyServer(nonza, mox.saslXmlns);
      if (error != null) return moxlib.Result(error);
      attributes.setAuthenticated();
      return const moxlib.Result(mox.NegotiatorState.done);
    }
    if (nonza.tag == 'failure' && nonza.children.isNotEmpty) {
      return super.negotiate(nonza);
    }
    if (nonza.tag != 'challenge' ||
        nonza.children.isNotEmpty ||
        _expectedProof != null) {
      return moxlib.Result(InvalidScramChallengeError());
    }
    try {
      return await super.negotiate(nonza);
    } on StaleScramCredentialError catch (error) {
      return moxlib.Result(error);
    } on InvalidScramChallengeError catch (error) {
      return moxlib.Result(error);
    }
  }

  @override
  Future<moxlib.Result<bool, mox.NegotiatorError>> onSasl2Success(
    mox.XMLNode response,
  ) async {
    if (pickedForSasl2 && state != mox.NegotiatorState.done) {
      return moxlib.Result(mox.InvalidServerSignatureError());
    }
    return const moxlib.Result(true);
  }
}

final class SaslScramNegotiator extends AxiScramNegotiator {
  SaslScramNegotiator({
    Object? legacyBinding,
    Future<bool> Function(String)? saveLegacyBinding,
  }) : _legacyBinding = legacyBinding,
       _saveLegacyBinding = saveLegacyBinding,
       super(10, mox.ScramHashType.sha512);

  final Future<bool> Function(String)? _saveLegacyBinding;
  static const _saveTimeout = Duration(seconds: 5);
  static const _keyBytes = 64;
  static const _encodedKeyLength = ((_keyBytes + 2) ~/ 3) * 4;

  Object? _legacyBinding;
  String? _pendingLegacyBinding;

  @override
  void reset() {
    _pendingLegacyBinding = null;
    _saltedPassword = null;
    super.reset();
  }

  @override
  Future<mox.NegotiatorError?> _verifyServer(
    mox.XMLNode? data,
    String namespace,
  ) async {
    final nonce = clientNonce;
    final error = await super._verifyServer(data, namespace);
    if (error != null) return error;
    if (nonce == null || nonce != clientNonce) {
      return InvalidScramChallengeError();
    }
    final binding = _pendingLegacyBinding;
    if (binding != null) {
      final save = _saveLegacyBinding;
      if (save != null) {
        final saved = await save(
          binding,
        ).timeout(_saveTimeout, onTimeout: () => false);
        if (!saved) return InvalidScramChallengeError();
      }
      if (nonce != clientNonce || _pendingLegacyBinding != binding) {
        return InvalidScramChallengeError();
      }
      _legacyBinding = binding;
      _pendingLegacyBinding = null;
    }
    return null;
  }

  String? get saltedPassword =>
      attributes.isAuthenticated() ? _saltedPassword : null;
  String? _saltedPassword;

  @override
  Future<List<int>> calculateSaltedPassword(String salt, int iterations) async {
    final settings =
        attributes.getConnectionSettings() as XmppConnectionSettings;
    final nonce = clientNonce;
    final parameters = jsonEncode([
      settings.jid.toBare().toString(),
      mechanismName,
      salt,
      iterations,
    ]);
    final binding = sha256.convert(utf8.encode(parameters)).toString();
    final prefix = 'scram-v1:$binding:';
    _pendingLegacyBinding = null;
    late final List<int> salted;
    if (settings.passwordPreHashed) {
      final saved = settings.password;
      final legacy = !saved.contains(':');
      if (legacy) {
        if (_legacyBinding != null && _legacyBinding != binding) {
          throw StaleScramCredentialError();
        }
      } else if (!saved.startsWith(prefix)) {
        throw StaleScramCredentialError();
      }
      final key = legacy ? saved : saved.substring(prefix.length);
      if (key.length != _encodedKeyLength) throw InvalidScramChallengeError();
      try {
        salted = base64Decode(key);
      } on FormatException {
        throw InvalidScramChallengeError();
      }
      if (salted.length != _keyBytes || base64Encode(salted) != key) {
        throw InvalidScramChallengeError();
      }
      if (legacy && _legacyBinding == null) _pendingLegacyBinding = binding;
    } else {
      salted = await super.calculateSaltedPassword(salt, iterations);
    }
    if (nonce != clientNonce ||
        !identical(settings, attributes.getConnectionSettings())) {
      throw InvalidScramChallengeError();
    }
    _saltedPassword = '$prefix${base64Encode(salted)}';
    return salted;
  }

  @override
  Future<moxlib.Result<mox.NegotiatorState, mox.NegotiatorError>> negotiate(
    mox.XMLNode nonza,
  ) async {
    return _makeSaslFailuresNonRecoverable(await super.negotiate(nonza));
  }
}
