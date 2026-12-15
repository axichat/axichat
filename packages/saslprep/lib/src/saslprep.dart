import 'dart:typed_data';

import 'package:unorm_dart/unorm_dart.dart' as unorm;

import 'code_points/bidirectional_l.dart';
import 'code_points/bidirectional_r_al.dart';
import 'code_points/commonly_mapped_to_nothing.dart';
import 'code_points/non_ascii_space_characters.dart';
import 'code_points/prohibited_characters.dart';
import 'code_points/unassigned.dart';
import 'saslprep_options.dart';

class Saslprep {
  static Uint32List toCodePoints(String input) {
    var codePoints = Uint32List(input.length);
    var sizeOffset = 0;
    var codePointIndex = 0;
    for (var i = 0; i < input.length; i++) {
      var before = input.codeUnitAt(i);

      if (before >= 0xd800 && before <= 0xdbff && input.length > i + 1) {
        var next = input.codeUnitAt(i + 1);

        if (next >= 0xdc00 && next <= 0xdfff) {
          codePoints[codePointIndex++] =
              ((before - 0xd800) * 0x400 + next - 0xdc00 + 0x10000);
          i++;
          sizeOffset++;
          continue;
        }
      }
      codePoints[codePointIndex++] = before;
    }
    codePoints = codePoints.sublist(0, codePoints.length - sizeOffset);
    return codePoints;
  }

  static String saslprep(String input, {SaslprepOptions? options}) {
    if (input.isEmpty) {
      return '';
    }

    var mappedInput = toCodePoints(input)
        .map(
          (character) =>
              (nonAsciiSpaceCharacters.contains(character) ? 0x20 : character),
        )
        .where((character) => !commonlyMappedToNothing.contains(character));

    var normalizedInput = unorm.nfkc(String.fromCharCodes(mappedInput));

    var normalizedMap = toCodePoints(normalizedInput);

    var hasProhibited = normalizedMap.any(
      (character) => prohibitedCharacters.contains(character),
    );

    if (hasProhibited) {
      throw Exception(
        'Prohibited character, see https://tools.ietf.org/html/rfc4013#section-2.3',
      );
    }

    if (options == null || options.allowUnassigned != true) {
      var hasUnassigned = normalizedMap.any(
        (character) => unassignedCodePoints.contains(character),
      );
      if (hasUnassigned) {
        throw Exception(
          'Unassigned code point, see https://tools.ietf.org/html/rfc4013#section-2.5',
        );
      }
    }

    var hasBidiRAL = normalizedMap.any(
      (character) => bidirectionalRandAL.contains(character),
    );
    var hasBidiL = normalizedMap.any(
      (character) => bidirectionalL.contains(character),
    );

    if (hasBidiRAL && hasBidiL) {
      throw Exception(
        'String must not contain RandALCat and LCat at the same time, see https://tools.ietf.org/html/rfc3454#section-6',
      );
    }

    var isFirstBidiRAL = bidirectionalRandAL.contains(
      normalizedInput.codeUnitAt(0),
    );
    var isLastBidiRAL = bidirectionalRandAL.contains(
      normalizedInput.codeUnitAt(normalizedInput.length - 1),
    );

    if (hasBidiRAL && !(isFirstBidiRAL && isLastBidiRAL)) {
      throw Exception(
        'Bidirectional RandALCat character must be the first and the last character of the string, see https://tools.ietf.org/html/rfc3454#section-6',
      );
    }

    return normalizedInput;
  }
}
