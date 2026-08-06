// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:axichat/src/common/address_tools.dart';
import 'package:cryptography/cryptography.dart' as cryptography;
import 'package:libsignal_protocol_dart/libsignal_protocol_dart.dart' as signal;
// ignore: implementation_imports
import 'package:libsignal_protocol_dart/src/invalid_message_exception.dart'
    as signal_error;
import 'package:moxxmpp/moxxmpp.dart' as mox;
// ignore: depend_on_referenced_packages
import 'package:protobuf/protobuf.dart' as protobuf;

part 'legacy_omemo_codec.dart';
part 'legacy_omemo_engine.dart';
part 'legacy_omemo_store.dart';
part 'legacy_omemo_types.dart';
