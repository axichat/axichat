// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/omemo/legacy_omemo.dart';

final class LegacyOmemoCodec {
  const LegacyOmemoCodec();

  static const String namespace = 'eu.siacs.conversations.axolotl';
  static const int contentKeyLength = 16;
  static const int authenticationTagLength = 16;
  static const int ivLength = 12;
  static const int legacyIvLength = 16;

  mox.XMLNode encode(LegacyOmemoEnvelope envelope) => mox.XMLNode.xmlns(
    tag: 'encrypted',
    xmlns: namespace,
    children: <mox.XMLNode>[
      mox.XMLNode(
        tag: 'header',
        attributes: <String, String>{'sid': envelope.senderDeviceId.toString()},
        children: <mox.XMLNode>[
          ...envelope.keys.map(
            (key) => mox.XMLNode(
              tag: 'key',
              attributes: <String, String>{
                'rid': key.recipientDeviceId.toString(),
                if (key.preKey) 'prekey': 'true',
              },
              text: base64.encode(key._data),
            ),
          ),
          mox.XMLNode(tag: 'iv', text: base64.encode(envelope._iv)),
        ],
      ),
      if (envelope.protectedContent)
        mox.XMLNode.xmlns(tag: 'content', xmlns: LegacyOmemoContent.namespace),
      if (envelope._payload case final payload?)
        mox.XMLNode(tag: 'payload', text: base64.encode(payload)),
    ],
  );

  bool isKeyTransport(mox.XMLNode encrypted) =>
      encrypted.tag == 'encrypted' &&
      encrypted.xmlns == namespace &&
      encrypted.findTags('payload').isEmpty;

  bool isProtocolOnlyArchiveStanza(
    mox.Stanza stanza, {
    required bool Function(String)? isMucJid,
  }) {
    final encrypted = stanza.firstTag('encrypted', xmlns: namespace);
    if (encrypted == null) return false;
    if (stanza.type == 'groupchat' || isKeyTransport(encrypted)) return true;
    final from = stanza.from;
    if (from == null || !mox.JID.isValidJID(from)) return false;
    return isMucJid?.call(mox.JID.fromString(from).toBare().toString()) == true;
  }

  LegacyOmemoEnvelope decode(mox.XMLNode encrypted) {
    if (encrypted.tag != 'encrypted' || encrypted.xmlns != namespace) {
      throw const LegacyOmemoException(LegacyOmemoFailure.malformedEnvelope);
    }

    final headers = encrypted.findTags('header');
    final payloads = encrypted.findTags('payload');
    final formats = encrypted.findTags('content');
    if (headers.length != 1 ||
        payloads.length > 1 ||
        formats.length > 1 ||
        (formats.isNotEmpty &&
            (formats.single.xmlns != LegacyOmemoContent.namespace ||
                payloads.isEmpty))) {
      throw const LegacyOmemoException(LegacyOmemoFailure.malformedEnvelope);
    }

    final header = headers.single;
    final senderDeviceId = _legacyOmemoDeviceIdAttribute(header, 'sid');
    final keyNodes = header.findTags('key');
    final ivNodes = header.findTags('iv');
    if (keyNodes.isEmpty || ivNodes.length != 1) {
      throw const LegacyOmemoException(LegacyOmemoFailure.malformedEnvelope);
    }

    final keys = <LegacyOmemoEncryptedKey>[];
    for (final keyNode in keyNodes) {
      final data = _legacyOmemoBase64(
        keyNode.text,
        failure: LegacyOmemoFailure.malformedEnvelope,
      );
      if (data.isEmpty) {
        throw const LegacyOmemoException(LegacyOmemoFailure.malformedEnvelope);
      }
      keys.add(
        LegacyOmemoEncryptedKey(
          recipientDeviceId: _legacyOmemoDeviceIdAttribute(keyNode, 'rid'),
          data: data,
          preKey: _legacyOmemoBooleanAttribute(keyNode, 'prekey'),
        ),
      );
    }

    final iv = _legacyOmemoBase64(
      ivNodes.single.text,
      failure: LegacyOmemoFailure.malformedEnvelope,
    );
    if (iv.length != ivLength && iv.length != legacyIvLength) {
      throw const LegacyOmemoException(LegacyOmemoFailure.malformedEnvelope);
    }

    return LegacyOmemoEnvelope(
      senderDeviceId: senderDeviceId,
      protectedContent: formats.isNotEmpty,
      keys: keys,
      iv: iv,
      payload: payloads.isEmpty
          ? null
          : _legacyOmemoBase64(
              payloads.single.text,
              failure: LegacyOmemoFailure.malformedEnvelope,
            ),
    );
  }
}

final class LegacyOmemoContent {
  static const namespace = 'urn:axichat:omemo-content:2';
  static const _prefix = '$namespace\n';

  static final _authenticatedFormat = utf8.encode(namespace);

  static String encode({
    required String from,
    required String to,
    required String id,
    required List<mox.XMLNode> children,
  }) =>
      '$_prefix${jsonEncode({'from': from, 'to': to, 'id': id, 'content': children.map(_encodeNode).toList(growable: false)})}';

  static List<mox.XMLNode> decode(
    String text, {
    required String from,
    required String? to,
    required String? id,
  }) {
    if (to == null ||
        id == null ||
        !isWithinUtf8ByteLimit(text, maxBytes: maxXmppStanzaBytes)) {
      throw const LegacyOmemoException(LegacyOmemoFailure.malformedEnvelope);
    }
    try {
      if (!text.startsWith(_prefix)) {
        throw const FormatException('Missing OMEMO content prefix');
      }
      final value = jsonDecode(text.substring(_prefix.length));
      if (value
          case {
            'from': final String sender,
            'to': final String recipient,
            'id': final String stanzaId,
            'content': final List<Object?> nodes,
          }
          when sameBareAddress(sender, from) &&
              sameBareAddress(recipient, to) &&
              stanzaId == id) {
        return nodes
            .map((node) => _decodeNode(node, 1))
            .toList(growable: false);
      }
    } on FormatException {
      throw const LegacyOmemoException(LegacyOmemoFailure.malformedEnvelope);
    }
    throw const LegacyOmemoException(LegacyOmemoFailure.malformedEnvelope);
  }

  static Map<String, Object?> _encodeNode(mox.XMLNode node) => {
    'tag': node.tag,
    'attributes': node.attributes.map((key, value) => MapEntry(key, '$value')),
    'text': ?node.text,
    'children': node.children.map(_encodeNode).toList(growable: false),
  };

  static mox.XMLNode _decodeNode(Object? value, int depth) {
    if (value case {
      'tag': final String tag,
      'attributes': final Map<String, dynamic> attributes,
      'children': final List<Object?> children,
    } when depth <= maxXmppStanzaDepth) {
      final text = (value as Map<String, dynamic>)['text'];
      if (tag.isNotEmpty &&
          (text == null || text is String) &&
          attributes.values.every((attribute) => attribute is String)) {
        return mox.XMLNode(
          tag: tag,
          attributes: attributes,
          text: text as String?,
          children: children
              .map((child) => _decodeNode(child, depth + 1))
              .toList(growable: false),
        );
      }
    }
    throw const LegacyOmemoException(LegacyOmemoFailure.malformedEnvelope);
  }
}

final class LegacyOmemoPepCodec {
  const LegacyOmemoPepCodec();

  static const String deviceListNode =
      '${LegacyOmemoCodec.namespace}.devicelist';
  static const String deviceListNotifyFeature = '$deviceListNode+notify';
  static const String bundleNodePrefix =
      '${LegacyOmemoCodec.namespace}.bundles';
  static const String currentItemId = 'current';

  String bundleNode(int deviceId) {
    if (!LegacyOmemoDeviceAddress.isValidDeviceId(deviceId)) {
      throw RangeError.range(
        deviceId,
        1,
        LegacyOmemoDeviceAddress.maxDeviceId,
        'deviceId',
      );
    }
    return '$bundleNodePrefix:$deviceId';
  }

  mox.XMLNode encodeDeviceList(LegacyOmemoDeviceList deviceList) =>
      mox.XMLNode.xmlns(
        tag: 'list',
        xmlns: LegacyOmemoCodec.namespace,
        children: deviceList.sortedDeviceIds
            .map(
              (deviceId) => mox.XMLNode(
                tag: 'device',
                attributes: <String, String>{'id': deviceId.toString()},
              ),
            )
            .toList(growable: false),
      );

  LegacyOmemoDeviceList decodeDeviceList(mox.XMLNode list) {
    if (list.tag != 'list' || list.xmlns != LegacyOmemoCodec.namespace) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidBundle);
    }
    final deviceIds = <int>[];
    for (final device in list.findTags('device')) {
      try {
        deviceIds.add(
          _legacyOmemoDeviceIdAttribute(
            device,
            'id',
            failure: LegacyOmemoFailure.invalidBundle,
          ),
        );
      } on LegacyOmemoException {
        continue;
      }
    }
    return LegacyOmemoDeviceList(deviceIds);
  }

  mox.XMLNode encodeBundle(
    LegacyOmemoBundle bundle, {
    bool advertiseProtectedContent = false,
  }) => mox.XMLNode.xmlns(
    tag: 'bundle',
    xmlns: LegacyOmemoCodec.namespace,
    children: <mox.XMLNode>[
      if (advertiseProtectedContent)
        mox.XMLNode.xmlns(tag: 'content', xmlns: LegacyOmemoContent.namespace),
      mox.XMLNode(
        tag: 'signedPreKeyPublic',
        attributes: <String, String>{
          'signedPreKeyId': bundle.signedPreKeyId.toString(),
        },
        text: base64.encode(bundle._signedPreKeyPublic),
      ),
      mox.XMLNode(
        tag: 'signedPreKeySignature',
        text: base64.encode(bundle._signedPreKeySignature),
      ),
      mox.XMLNode(tag: 'identityKey', text: base64.encode(bundle._identityKey)),
      mox.XMLNode.xmlns(
        tag: 'prekeys',
        xmlns: LegacyOmemoCodec.namespace,
        children:
            (bundle._preKeys.entries.toList()
                  ..sort((left, right) => left.key.compareTo(right.key)))
                .map(
                  (entry) => mox.XMLNode(
                    tag: 'preKeyPublic',
                    attributes: <String, String>{
                      'preKeyId': entry.key.toString(),
                    },
                    text: base64.encode(entry.value),
                  ),
                )
                .toList(growable: false),
      ),
    ],
  );

  LegacyOmemoBundle decodeBundle(mox.XMLNode bundle) {
    if (bundle.tag != 'bundle' || bundle.xmlns != LegacyOmemoCodec.namespace) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidBundle);
    }

    final signedPreKeyPublic = _legacyOmemoSingleChild(
      bundle,
      'signedPreKeyPublic',
    );
    final signedPreKeySignature = _legacyOmemoSingleChild(
      bundle,
      'signedPreKeySignature',
    );
    final identityKey = _legacyOmemoSingleChild(bundle, 'identityKey');
    final preKeys = _legacyOmemoSingleChild(bundle, 'prekeys');

    final decodedPreKeys = <int, Uint8List>{};
    for (final preKey in preKeys.findTags('preKeyPublic')) {
      final decoded = _decodeLegacyOmemoPreKey(preKey);
      if (decoded != null) {
        decodedPreKeys.putIfAbsent(decoded.key, () => decoded.value);
      }
    }
    if (decodedPreKeys.isEmpty) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidBundle);
    }

    final decodedBundle = LegacyOmemoBundle(
      signedPreKeyId: _legacyOmemoPositiveIntAttribute(
        signedPreKeyPublic,
        'signedPreKeyId',
        failure: LegacyOmemoFailure.invalidBundle,
      ),
      signedPreKeyPublic: _legacyOmemoBase64(
        signedPreKeyPublic.text,
        failure: LegacyOmemoFailure.invalidBundle,
      ),
      signedPreKeySignature: _legacyOmemoBase64(
        signedPreKeySignature.text,
        failure: LegacyOmemoFailure.invalidBundle,
      ),
      identityKey: _legacyOmemoBase64(
        identityKey.text,
        failure: LegacyOmemoFailure.invalidBundle,
      ),
      preKeys: decodedPreKeys,
      supportsProtectedContent:
          bundle.firstTag('content', xmlns: LegacyOmemoContent.namespace) !=
          null,
    );
    _validateLegacyOmemoBundleKeys(decodedBundle);
    return decodedBundle;
  }
}

mox.XMLNode _legacyOmemoSingleChild(mox.XMLNode parent, String tag) {
  final matches = parent.findTags(tag);
  if (matches.length != 1) {
    throw const LegacyOmemoException(LegacyOmemoFailure.invalidBundle);
  }
  return matches.single;
}

MapEntry<int, Uint8List>? _decodeLegacyOmemoPreKey(mox.XMLNode preKey) {
  try {
    final preKeyId = _legacyOmemoPositiveIntAttribute(
      preKey,
      'preKeyId',
      failure: LegacyOmemoFailure.invalidBundle,
    );
    if (!LegacyOmemoBundle.isValidKeyId(preKeyId)) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidBundle);
    }
    final publicKey = _legacyOmemoBase64(
      preKey.text,
      failure: LegacyOmemoFailure.invalidBundle,
    );
    signal.Curve.decodePoint(publicKey, 0);
    return MapEntry<int, Uint8List>(preKeyId, publicKey);
  } on LegacyOmemoException {
    return null;
  } on signal.InvalidKeyException {
    return null;
  }
}

int _legacyOmemoDeviceIdAttribute(
  mox.XMLNode node,
  String name, {
  LegacyOmemoFailure failure = LegacyOmemoFailure.malformedEnvelope,
}) {
  final value = _legacyOmemoPositiveIntAttribute(node, name, failure: failure);
  if (!LegacyOmemoDeviceAddress.isValidDeviceId(value)) {
    throw LegacyOmemoException(failure);
  }
  return value;
}

int _legacyOmemoPositiveIntAttribute(
  mox.XMLNode node,
  String name, {
  required LegacyOmemoFailure failure,
}) {
  final raw = node.attributes[name]?.toString();
  final value = raw == null ? null : int.tryParse(raw);
  if (value == null || value <= 0) {
    throw LegacyOmemoException(failure);
  }
  return value;
}

bool _legacyOmemoBooleanAttribute(mox.XMLNode node, String name) {
  final raw = node.attributes[name]?.toString();
  return switch (raw) {
    null || 'false' || '0' => false,
    'true' || '1' => true,
    _ => throw const LegacyOmemoException(LegacyOmemoFailure.malformedEnvelope),
  };
}

Uint8List _legacyOmemoBase64(
  String? encoded, {
  required LegacyOmemoFailure failure,
}) {
  try {
    return _copyLegacyOmemoBytes(base64.decode((encoded ?? '').trim()));
  } on FormatException catch (error) {
    throw LegacyOmemoException(failure, cause: error);
  }
}

void _validateLegacyOmemoBundleKeys(LegacyOmemoBundle bundle) {
  try {
    final identityKey = signal.IdentityKey.fromBytes(bundle._identityKey, 0);
    final signedPreKey = signal.Curve.decodePoint(
      bundle._signedPreKeyPublic,
      0,
    );
    if (!signal.Curve.verifySignature(
      identityKey.publicKey,
      signedPreKey.serialize(),
      bundle.signedPreKeySignature,
    )) {
      throw const LegacyOmemoException(LegacyOmemoFailure.invalidBundle);
    }
    for (final preKey in bundle._preKeys.values) {
      signal.Curve.decodePoint(preKey, 0);
    }
  } on signal.InvalidKeyException catch (error) {
    throw LegacyOmemoException(LegacyOmemoFailure.invalidBundle, cause: error);
  }
}

void _validateLegacyOmemoAgreementKey(Uint8List serialized) {
  if (serialized.length != 33 || serialized.first != signal.Curve.djbType) {
    throw signal.InvalidKeyException('Invalid OMEMO agreement key');
  }
  final probe = Uint8List(32);
  x25519.ScalarMult(probe, Uint8List(32), serialized.sublist(1));
  var nonZero = 0;
  for (final byte in probe) {
    nonZero |= byte;
  }
  if (nonZero == 0) {
    throw signal.InvalidKeyException('Low-order OMEMO agreement key');
  }
}

void _validateLegacyOmemoSignalMessage(signal.SignalMessage message) {
  const blockLength = 16;
  final body = message.getBody();
  if (body.isEmpty || body.length % blockLength != 0) {
    throw signal_error.InvalidMessageException(
      'Invalid OMEMO ciphertext length',
    );
  }
  _validateLegacyOmemoAgreementKey(message.getSenderRatchetKey().serialize());
}
