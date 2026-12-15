import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:saslprep/src/code_points/bidirectional_l.dart';
import 'package:saslprep/src/code_points/bidirectional_r_al.dart';
import 'package:saslprep/src/code_points/commonly_mapped_to_nothing.dart';
import 'package:saslprep/src/code_points/non_ascii_space_characters.dart';
import 'package:saslprep/src/code_points/prohibited_characters.dart';
import 'package:saslprep/src/code_points/unassigned.dart';

void main() {
  const upstreamSha256 =
      '4bc8d0811e6fe60f15eab2288db3f45b3bb6d9b4915de214dd69deac6a127d7a';
  final lookups = <bool Function(int)>[
    unassignedCodePoints.contains,
    prohibitedCharacters.contains,
    bidirectionalL.contains,
    bidirectionalRandAL.contains,
    nonAsciiSpaceCharacters.contains,
    commonlyMappedToNothing.contains,
  ];
  const lastCodePoint = 0x10ffff;
  final membership = Uint8List(lastCodePoint + 1);
  for (final (index, contains) in lookups.indexed) {
    for (var point = 0; point <= lastCodePoint; point++) {
      if (contains(point)) membership[point] |= 1 << index;
    }
  }
  if (sha256.convert(membership).toString() != upstreamSha256) {
    throw StateError('Unicode membership differs from saslprep 1.0.3.');
  }
}
