// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:cryptography/cryptography.dart' as cryptography;
import 'package:equatable/equatable.dart';
import 'package:libsignal_protocol_dart/libsignal_protocol_dart.dart' as signal;
// ignore: implementation_imports
import 'package:libsignal_protocol_dart/src/invalid_message_exception.dart'
    as signal_error;
// ignore: implementation_imports
import 'package:libsignal_protocol_dart/src/state/whisper_text_protocol.pb.dart'
    as signal_proto;
import 'package:moxxmpp/moxxmpp.dart' as mox;
import 'package:protobuf/protobuf.dart' as protobuf;
import 'package:x25519/x25519.dart' as x25519;

part 'legacy_omemo_codec.dart';
part 'legacy_omemo_engine.dart';
part 'legacy_omemo_store.dart';
part 'legacy_omemo_types.dart';

final class LegacyOmemoEnvelopeDigest implements mox.StanzaHandlerExtension {
  const LegacyOmemoEnvelopeDigest(this.value);
  final String value;
}

mox.TypedMap<mox.StanzaHandlerExtension> legacyOmemoFailureContext(
  mox.TypedMap<mox.StanzaHandlerExtension> extensions, {
  mox.Stanza? stanza,
}) => mox.TypedMap<mox.StanzaHandlerExtension>.fromList(
  <mox.StanzaHandlerExtension>[
    if (stanza?.firstTag('no-store', xmlns: mox.messageProcessingHintsXmlns) !=
            null ||
        extensions.get<mox.MessageProcessingHintData>()?.hints.contains(
              mox.MessageProcessingHint.noStore,
            ) ==
            true)
      const mox.MessageProcessingHintData([mox.MessageProcessingHint.noStore]),
    ?extensions.get<LegacyOmemoEnvelopeDigest>(),
    ?extensions.get<mox.MAMContextData>(),
    ?extensions.get<mox.CarbonsData>(),
    ?extensions.get<mox.DelayedDeliveryData>(),
  ],
);

mox.MessageEvent legacyOmemoFailureEvent(mox.MessageEvent event) =>
    event.encryptionError == null
    ? event
    : mox.MessageEvent(
        event.from,
        event.to,
        true,
        legacyOmemoFailureContext(event.extensions),
        id: event.id,
        type: event.type,
        encryptionError: event.encryptionError,
        isFromMAM: event.isFromMAM,
      );
