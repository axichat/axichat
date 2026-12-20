// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

class XmppClientNegotiator extends mox.ClientToServerNegotiator {
  XmppClientNegotiator() : super();

  void Function()? onEndpointAccepted;
  bool _rejected = false;

  @override
  void reset() {
    super.reset();
    _rejected = false;
  }

  @override
  Future<void> negotiate(XMPPStreamObject event) async {
    if (_rejected) return;
    if (event is XMPPStreamElement) {
      final node = event.node;
      final tls = negotiators[mox.startTlsNegotiator];
      if (node.tag == 'failure' &&
          node.xmlns == mox.startTlsXmlns &&
          tls is XmppStartTlsNegotiator &&
          tls._needsUpgrade) {
        return super.negotiate(event);
      }
      if (node.tag == 'success' ||
          node.tag == 'challenge' ||
          node.tag == 'failure') {
        final sasl2 = negotiators[mox.sasl2Negotiator];
        final expected = sasl2 is AxiSasl2Negotiator && sasl2._authenticating
            ? mox.sasl2Xmlns
            : mox.saslXmlns;
        if (node.xmlns != expected) {
          await handleError(_XmppSessionIdentityError());
          return;
        }
      }
    }
    await super.negotiate(event);
  }

  @override
  void register(
    mox.NegotiationsDoneCallback onNegotiationsDone,
    mox.ErrorCallback handleError,
    mox.IsAuthenticatedFunction isAuthenticated,
    mox.SendNonzaFunction sendNonza,
    mox.GetConnectionSettingsFunction getConnectionSettings,
    mox.ResetStreamParserFunction resetStreamParser,
  ) {
    Future<void> reject(mox.XmppError error) async {
      _rejected = true;
      await handleError(error);
    }

    super.register(
      () async {
        final binding = negotiators[mox.resourceBindingNegotiator];
        if (_rejected ||
            !isAuthenticated() ||
            binding is! XmppResourceNegotiator ||
            !binding._confirmed) {
          await reject(_XmppSessionIdentityError());
          return;
        }
        onEndpointAccepted?.call();
        await onNegotiationsDone();
      },
      reject,
      isAuthenticated,
      sendNonza,
      getConnectionSettings,
      resetStreamParser,
    );
  }
}

class XmppStartTlsNegotiator extends mox.StartTlsNegotiator {
  bool get _needsUpgrade => !attributes.getSocket().isSecure();

  @override
  bool matchesFeature(List<mox.XMLNode> features) =>
      _needsUpgrade && super.matchesFeature(features);
}

class XmppTlsRequirementNegotiator extends mox.XmppFeatureNegotiatorBase {
  XmppTlsRequirementNegotiator()
    : super(
        _tlsRequirementNegotiatorPriority,
        _tlsRequirementSendStreamHeader,
        _tlsRequirementNegotiatorXmlns,
        _tlsRequirementNegotiatorId,
      );

  @override
  bool matchesFeature(List<mox.XMLNode> features) =>
      _tlsRequirementMatchesAllFeatures;

  @override
  Future<moxlib.Result<mox.NegotiatorState, mox.NegotiatorError>> negotiate(
    mox.XMLNode nonza,
  ) async {
    if (attributes.getSocket().isSecure()) {
      return const moxlib.Result(mox.NegotiatorState.done);
    }
    if (!_hasStartTlsFeature(nonza)) {
      return moxlib.Result(_XmppTlsRequiredError());
    }
    return const moxlib.Result(mox.NegotiatorState.done);
  }

  bool _hasStartTlsFeature(mox.XMLNode nonza) {
    if (nonza.tag != _streamFeaturesTag) {
      return _tlsRequirementNonFeatureDefault;
    }
    return nonza.children.any(
      (feature) => feature.attributes['xmlns'] == mox.startTlsXmlns,
    );
  }
}

class _XmppTlsRequiredError extends mox.NegotiatorError {
  _XmppTlsRequiredError();

  @override
  bool isRecoverable() => _tlsRequirementErrorRecoverable;

  @override
  String toString() => _tlsRequirementErrorMessage;
}

final class _XmppSessionIdentityError extends mox.NegotiatorError {
  @override
  bool isRecoverable() => false;
}

mox.JID? _sessionJid(String raw, mox.JID account) {
  if (raw != raw.trim() || raw.contains(RegExp(r'[\x00-\x1f\x7f-\x9f]'))) {
    return null;
  }
  final jid = parseJid(raw);
  if (jid == null ||
      jid.domain != jid.domain.trim() ||
      jid.domain.endsWith('.') ||
      validatedAccountAddress(jid.toBare().toString()) == null ||
      !sameBareAddress(jid.toBare().toString(), account.toBare().toString())) {
    return null;
  }
  return jid;
}

final class XmppResourceNegotiator extends mox.ResourceBindingNegotiator {
  XmppResourceNegotiator({this.resource});

  final String? resource;
  String? _requestId;
  mox.JID? _expected;
  mox.JID? _bound;

  @override
  void reset() {
    super.reset();
    _requestId = null;
    _bound = null;
    _expected = attributes.getConnectionSettings().jid.toBare();
  }

  bool get _current {
    final expected = _expected;
    return expected != null &&
        expected.bareCompare(attributes.getConnectionSettings().jid) &&
        attributes.getSocket().isSecure();
  }

  bool get _confirmed {
    final bound = _bound;
    return _current &&
        bound != null &&
        bound.isFull() &&
        attributes.isAuthenticated() &&
        attributes.getConnection().resource == bound.resource;
  }

  Future<void> _acceptNewBinding(mox.JID jid) async {
    _bound = jid;
    final sm = attributes.getManagerById<mox.StreamManagementManager>(
      mox.smManager,
    );
    if (sm != null && sm.state.streamResumptionId != null) {
      await sm.resetState();
    }
  }

  bool _validBindSender(Object? from, mox.JID jid) {
    if (from == null) return true;
    if (from is! String || from.trim() != from) return false;
    if (from.toLowerCase() == jid.domain.toLowerCase()) return true;
    final sender = _sessionJid(from, jid.toBare());
    return sender != null &&
        (sender.isBare() || sender.resource == jid.resource);
  }

  bool _temporaryBindError(mox.XMLNode iq) {
    final error = iq.children.lastOrNull;
    if (error == null ||
        error.tag != 'error' ||
        (error.xmlns != null && error.xmlns != mox.stanzaXmlns) ||
        error.attributes['type'] != 'wait') {
      return false;
    }
    final condition = error.children
        .where(
          (node) => node.xmlns == mox.fullStanzaXmlns && node.tag != 'text',
        )
        .singleOrNull;
    if (condition == null) return false;
    if (iq.children.length == 1) return true;
    final echo = iq.children.first;
    if (iq.children.length != 2 ||
        echo.tag != 'bind' ||
        echo.xmlns != mox.bindXmlns) {
      return false;
    }
    if (resource == null) {
      return echo.children.isEmpty && echo.innerText().isEmpty;
    }
    final requested = echo.children.singleOrNull;
    return requested != null &&
        requested.tag == 'resource' &&
        (requested.xmlns == null || requested.xmlns == mox.bindXmlns) &&
        requested.innerText() == resource;
  }

  mox.JID? _readIdentity(mox.XMLNode? node, String namespace) {
    final expected = _expected;
    if (expected == null ||
        !_current ||
        node == null ||
        node.children.isNotEmpty ||
        (node.xmlns != null && node.xmlns != namespace)) {
      return null;
    }
    return _sessionJid(node.innerText(), expected);
  }

  @override
  bool matchesFeature(List<mox.XMLNode> features) {
    if (!attributes.isAuthenticated() ||
        _bound != null ||
        !features.any((f) => f.tag == 'bind' && f.xmlns == mox.bindXmlns)) {
      return false;
    }
    final sm = attributes.getNegotiatorById(mox.streamManagementNegotiator);
    return sm is! XmppStreamManagementNegotiator || !sm._willResume(features);
  }

  @override
  Future<moxlib.Result<mox.NegotiatorState, mox.NegotiatorError>> negotiate(
    mox.XMLNode nonza,
  ) async {
    final requestId = _requestId;
    if (requestId == null) {
      final id = const Uuid().v4();
      _requestId = id;
      attributes.sendNonza(
        mox.XMLNode.xmlns(
          tag: 'iq',
          xmlns: mox.stanzaXmlns,
          attributes: {'type': 'set', 'id': id},
          children: [
            mox.XMLNode.xmlns(
              tag: 'bind',
              xmlns: mox.bindXmlns,
              children: [
                if (resource case final value?)
                  mox.XMLNode(tag: 'resource', text: value),
              ],
            ),
          ],
        ),
      );
      return const moxlib.Result(mox.NegotiatorState.ready);
    }

    final expected = _expected;
    if (expected == null ||
        !attributes.isAuthenticated() ||
        !_current ||
        nonza.tag != 'iq' ||
        (nonza.xmlns != null && nonza.xmlns != mox.stanzaXmlns) ||
        nonza.attributes['id'] != requestId) {
      return moxlib.Result(_XmppSessionIdentityError());
    }
    if (nonza.attributes['type'] == 'error' &&
        _validBindSender(nonza.attributes['from'], expected) &&
        _temporaryBindError(nonza)) {
      return moxlib.Result(mox.ResourceBindingFailedError());
    }
    final bind = nonza.children.singleOrNull;
    final identity = bind?.children.singleOrNull;
    final jid = _readIdentity(identity, mox.bindXmlns);
    if (nonza.attributes['type'] != 'result' ||
        bind?.tag != 'bind' ||
        bind?.xmlns != mox.bindXmlns ||
        identity?.tag != 'jid' ||
        jid == null ||
        jid.isBare() ||
        !_validBindSender(nonza.attributes['from'], jid)) {
      return moxlib.Result(_XmppSessionIdentityError());
    }
    await _acceptNewBinding(jid);
    attributes.setResource(jid.resource);
    return const moxlib.Result(mox.NegotiatorState.done);
  }
}

enum _Sasl2Phase {
  initial,
  authenticating,
  challengeAnswered,
  awaitingFeatures,
}

final class AxiSasl2Negotiator extends mox.Sasl2Negotiator {
  AxiSasl2Negotiator({this.retryTemporaryAuthFailure = false});

  final bool retryTemporaryAuthFailure;

  _Sasl2Phase _phase = _Sasl2Phase.initial;
  bool _requestedBind = false;
  bool get _authenticating =>
      _phase == _Sasl2Phase.authenticating ||
      _phase == _Sasl2Phase.challengeAnswered;

  @override
  void reset() {
    super.reset();
    _phase = _Sasl2Phase.initial;
    _requestedBind = false;
  }

  @override
  bool matchesFeature(List<mox.XMLNode> features) =>
      !attributes.isAuthenticated() &&
      features.any(
        (f) => f.tag == 'authentication' && f.xmlns == mox.sasl2Xmlns,
      ) &&
      super.matchesFeature(features);

  mox.JID? _authorizationJid(
    mox.XMLNode success,
    XmppResourceNegotiator binding,
  ) {
    final identifiers = success.findTags('authorization-identifier');
    final aliases = success.findTags('authorization-identity');
    if (aliases.isEmpty) {
      return binding._readIdentity(identifiers.singleOrNull, mox.sasl2Xmlns);
    }
    if (success.firstTag('bound', xmlns: mox.bind2Xmlns) == null) return null;
    final alias = binding._readIdentity(aliases.singleOrNull, mox.sasl2Xmlns);
    if (identifiers.isEmpty) return alias;
    final jid = binding._readIdentity(identifiers.singleOrNull, mox.sasl2Xmlns);
    return jid == alias ? jid : null;
  }

  static bool _isTemporaryAuthFailure(mox.XMLNode failure) {
    final condition = failure.children
        .where(
          (child) =>
              child.tag != 'text' &&
              (child.xmlns == null ||
                  child.xmlns == mox.saslXmlns ||
                  child.xmlns == mox.sasl2Xmlns),
        )
        .singleOrNull;
    return condition?.tag == 'temporary-auth-failure';
  }

  @override
  Future<moxlib.Result<mox.NegotiatorState, mox.NegotiatorError>> negotiate(
    mox.XMLNode nonza,
  ) async {
    if (_phase == _Sasl2Phase.awaitingFeatures) {
      if (nonza.tag != 'stream:features') {
        return moxlib.Result(_XmppSessionIdentityError());
      }
      return const moxlib.Result(mox.NegotiatorState.done);
    }
    if (_phase == _Sasl2Phase.initial) {
      final auth = nonza.firstTag('authentication', xmlns: mox.sasl2Xmlns);
      if (auth == null) return moxlib.Result(_XmppSessionIdentityError());
      _requestedBind =
          auth.firstTag('inline')?.firstTag('bind', xmlns: mox.bind2Xmlns) !=
          null;
      _phase = _Sasl2Phase.authenticating;
    } else if (nonza.tag == 'stream:features') {
      return moxlib.Result(_XmppSessionIdentityError());
    }
    final plain = attributes.getNegotiatorById<mox.SaslPlainNegotiator>(
      mox.saslPlainNegotiator,
    );
    if (nonza.tag != 'success') {
      if (nonza.tag == 'challenge' &&
          (nonza.children.isNotEmpty ||
              plain?.pickedForSasl2 == true ||
              _phase == _Sasl2Phase.challengeAnswered)) {
        return moxlib.Result(_XmppSessionIdentityError());
      }
      late final moxlib.Result<mox.NegotiatorState, mox.NegotiatorError> step;
      try {
        step = await super.negotiate(nonza);
      } on StaleScramCredentialError catch (error) {
        return moxlib.Result(error);
      } on InvalidScramChallengeError catch (error) {
        return moxlib.Result(error);
      }
      if (retryTemporaryAuthFailure &&
          nonza.tag == 'failure' &&
          step.isType<mox.SaslUnspecifiedError>() &&
          _isTemporaryAuthFailure(nonza)) {
        return step;
      }
      if (nonza.tag == 'challenge' && step.isType<mox.NegotiatorState>()) {
        _phase = _Sasl2Phase.challengeAnswered;
      }
      return _makeSaslFailuresNonRecoverable(step);
    }

    if (plain?.pickedForSasl2 != true &&
        _phase != _Sasl2Phase.challengeAnswered) {
      return moxlib.Result(_XmppSessionIdentityError());
    }
    final binding = attributes.getNegotiatorById(mox.resourceBindingNegotiator);
    if (binding is! XmppResourceNegotiator || nonza.xmlns != mox.sasl2Xmlns) {
      return moxlib.Result(_XmppSessionIdentityError());
    }
    final jid = _authorizationJid(nonza, binding);
    if (jid == null) return moxlib.Result(_XmppSessionIdentityError());
    final bound = nonza.findTags('bound');
    final resumed = nonza.findTags('resumed');
    final sm = attributes.getNegotiatorById(mox.streamManagementNegotiator);
    final valid = switch ((bound, resumed)) {
      ([final result], []) =>
        _requestedBind && jid.isFull() && result.xmlns == mox.bind2Xmlns,
      ([], [final result]) =>
        sm is XmppStreamManagementNegotiator && sm._matchesResume(result, jid),
      ([], []) => !_requestedBind && jid.isBare(),
      _ => false,
    };
    if (!valid) return moxlib.Result(_XmppSessionIdentityError());

    if (plain?.pickedForSasl2 != true) {
      final scram =
          const [
                mox.saslScramSha512Negotiator,
                mox.saslScramSha256Negotiator,
                mox.saslScramSha1Negotiator,
              ]
              .map((id) => attributes.getNegotiatorById(id))
              .whereType<AxiScramNegotiator>()
              .where((item) => item.pickedForSasl2)
              .singleOrNull;
      if (scram == null) {
        return moxlib.Result(mox.InvalidServerSignatureError());
      }
      final error = await scram._verifyServer(
        nonza.findTags('additional-data').singleOrNull,
        mox.sasl2Xmlns,
      );
      if (error != null) return moxlib.Result(error);
      scram.state = mox.NegotiatorState.done;
    }
    final result = _makeSaslFailuresNonRecoverable(
      await super.negotiate(nonza),
    );
    if (!result.isType<mox.NegotiatorState>() ||
        result.get<mox.NegotiatorState>() != mox.NegotiatorState.done) {
      return result;
    }
    if (!binding._current || !attributes.isAuthenticated()) {
      return moxlib.Result(_XmppSessionIdentityError());
    }
    if (bound.isNotEmpty) {
      if (nonza.firstTag('authorization-identifier') == null) {
        attributes.setResource(jid.resource);
      }
      if (sm is XmppStreamManagementNegotiator && sm._requestedId != null) {
        binding._bound = jid;
      } else {
        await binding._acceptNewBinding(jid);
      }
    }
    if (sm is XmppStreamManagementNegotiator) {
      final error = await sm._finishInline(nonza);
      if (error != null) return moxlib.Result(error);
    }
    if (resumed.isNotEmpty) {
      if (binding._bound == null) {
        return moxlib.Result(_XmppSessionIdentityError());
      }
      return const moxlib.Result(mox.NegotiatorState.skipRest);
    }
    _phase = _Sasl2Phase.awaitingFeatures;
    return const moxlib.Result(mox.NegotiatorState.ready);
  }
}

final class XmppStreamManagementNegotiator
    extends mox.StreamManagementNegotiator {
  String? _requestedId;
  bool _inlineEnable = false;

  SessionStreamManagementManager get _manager =>
      attributes.getManagerById<SessionStreamManagementManager>(mox.smManager)!;
  XmppResourceNegotiator get _binding =>
      attributes.getNegotiatorById<XmppResourceNegotiator>(
        mox.resourceBindingNegotiator,
      )!;

  mox.JID? get _previousJid {
    final session = _manager._session;
    if (session == null ||
        session.id != _manager.state.streamResumptionId ||
        !_binding._current ||
        !sameBareAddress(
          session.jid.toBare().toString(),
          attributes.getConnectionSettings().jid.toBare().toString(),
        )) {
      return null;
    }
    return session.jid;
  }

  @override
  void reset() {
    super.reset();
    _requestedId = null;
    _inlineEnable = false;
  }

  bool _willResume(List<mox.XMLNode> features) =>
      !resumeFailed &&
      _previousJid != null &&
      features.any((f) => f.tag == 'sm' && f.xmlns == mox.smXmlns);

  @override
  bool matchesFeature(List<mox.XMLNode> features) =>
      attributes.isAuthenticated() &&
      (_willResume(features) ||
          (_binding._confirmed && super.matchesFeature(features)));

  bool _matchesResume(mox.XMLNode response, mox.JID authorized) {
    final previous = _previousJid;
    final count = response.attributes['h'];
    final h = count is String ? int.tryParse(count, radix: 10) : null;
    return previous != null &&
        _requestedId != null &&
        h != null &&
        h >= 0 &&
        h <= 0xffffffff &&
        _requestedId == _manager.state.streamResumptionId &&
        response.xmlns == mox.smXmlns &&
        response.attributes['previd'] == _requestedId &&
        (authorized.isBare() || authorized.resource == previous.resource);
  }

  @override
  Future<List<mox.XMLNode>> onSasl2FeaturesReceived(
    mox.XMLNode sasl2Features,
  ) async {
    final previous = _previousJid;
    if (previous == null) return [];
    resource = previous.resource;
    final requests = await super.onSasl2FeaturesReceived(sasl2Features);
    if (requests.isNotEmpty) _requestedId = _manager.state.streamResumptionId;
    return requests;
  }

  @override
  Future<List<mox.XMLNode>> onBind2FeaturesReceived(
    List<String> bind2Features,
  ) async {
    final requests = await super.onBind2FeaturesReceived(bind2Features);
    _inlineEnable = requests.isNotEmpty;
    return requests;
  }

  @override
  Future<moxlib.Result<bool, mox.NegotiatorError>> onSasl2Success(
    mox.XMLNode response,
  ) async => const moxlib.Result(true);

  Future<mox.NegotiatorError?> _finishInline(mox.XMLNode response) async {
    if (_requestedId == null && !_inlineEnable) return null;
    if (_requestedId == null &&
        _binding._confirmed &&
        (!_inlineEnable ||
            response
                    .firstTag('bound', xmlns: mox.bind2Xmlns)
                    ?.firstTag('enabled', xmlns: mox.smXmlns) ==
                null)) {
      _requestedId = null;
      return null;
    }
    final previous = _previousJid;
    final result = await super.onSasl2Success(response);
    if (result.isType<mox.NegotiatorError>()) {
      return result.get<mox.NegotiatorError>();
    }
    if (isResumed) {
      _binding._bound = previous;
    } else if (_binding._confirmed && _inlineEnable) {
      state = mox.NegotiatorState.done;
    } else if (resumeFailed &&
        _requestedId != null &&
        response
                .firstTag('failed', xmlns: mox.smXmlns)
                ?.firstTag(
                  'feature-not-implemented',
                  xmlns: mox.fullStanzaXmlns,
                ) ==
            null) {
      state = mox.NegotiatorState.ready;
    }
    _requestedId = null;
    return null;
  }

  @override
  Future<moxlib.Result<mox.NegotiatorState, mox.NegotiatorError>> negotiate(
    mox.XMLNode nonza,
  ) async {
    final previous = _previousJid;
    if (nonza.tag == 'resumed') {
      if (previous == null ||
          !_matchesResume(
            nonza,
            attributes.getConnectionSettings().jid.toBare(),
          )) {
        return moxlib.Result(_XmppSessionIdentityError());
      }
    } else if (nonza.tag == 'stream:features') {
      if (previous != null) {
        resource = previous.resource;
        _requestedId = _manager.state.streamResumptionId;
      }
    }
    final result = await super.negotiate(nonza);
    if (isResumed) _binding._bound = previous;
    return result;
  }
}

moxlib.Result<mox.NegotiatorState, mox.NegotiatorError>
_makeSaslFailuresNonRecoverable(
  moxlib.Result<mox.NegotiatorState, mox.NegotiatorError> result,
) {
  if (!result.isType<mox.SaslError>() ||
      !result.get<mox.SaslError>().isRecoverable()) {
    return result;
  }
  return moxlib.Result(_NonRecoverableSaslError(result.get<mox.SaslError>()));
}

class _NonRecoverableSaslError extends mox.SaslError {
  _NonRecoverableSaslError(this.inner);

  final mox.SaslError inner;

  @override
  bool isRecoverable() => false;

  @override
  String toString() => inner.toString();
}
