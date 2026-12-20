// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

const int _bidiLeftToRightEmbedding = 0x202a;
const int _bidiRightToLeftEmbedding = 0x202b;
const int _bidiPopDirectionalFormatting = 0x202c;
const int _bidiLeftToRightOverride = 0x202d;
const int _bidiRightToLeftOverride = 0x202e;
const int _bidiLeftToRightIsolate = 0x2066;
const int _bidiRightToLeftIsolate = 0x2067;
const int _bidiFirstStrongIsolate = 0x2068;
const int _bidiPopDirectionalIsolate = 0x2069;
const int _bidiLeftToRightMark = 0x200e;
const int _bidiRightToLeftMark = 0x200f;
const int _bidiArabicLetterMark = 0x061c;
const int _zeroWidthSpace = 0x200b;
const int _zeroWidthNonJoiner = 0x200c;
const int _zeroWidthJoiner = 0x200d;
const int _wordJoiner = 0x2060;
const int _zeroWidthNoBreakSpace = 0xfeff;
const int _mongolianVowelSeparator = 0x180e;

const Set<int> _bidiControlCodePoints = <int>{
  _bidiLeftToRightEmbedding,
  _bidiRightToLeftEmbedding,
  _bidiPopDirectionalFormatting,
  _bidiLeftToRightOverride,
  _bidiRightToLeftOverride,
  _bidiLeftToRightIsolate,
  _bidiRightToLeftIsolate,
  _bidiFirstStrongIsolate,
  _bidiPopDirectionalIsolate,
  _bidiLeftToRightMark,
  _bidiRightToLeftMark,
  _bidiArabicLetterMark,
};

const Set<int> _zeroWidthCodePoints = <int>{
  _zeroWidthSpace,
  _zeroWidthNonJoiner,
  _zeroWidthJoiner,
  _wordJoiner,
  _zeroWidthNoBreakSpace,
  _mongolianVowelSeparator,
};

const Set<int> _unicodeControlCodePoints = <int>{
  ..._bidiControlCodePoints,
  ..._zeroWidthCodePoints,
};

class UnicodeSanitizedText {
  const UnicodeSanitizedText({required this.value, required this.hadControls});

  final String value;
  final bool hadControls;
}

bool containsBidiControlCharacters(String value) =>
    _containsUnicodeControls(value, _bidiControlCodePoints);

bool containsZeroWidthCharacters(String value) =>
    _containsUnicodeControls(value, _zeroWidthCodePoints);

bool containsUnicodeControlCharacters(String value) =>
    containsBidiControlCharacters(value) || containsZeroWidthCharacters(value);

UnicodeSanitizedText sanitizeUnicodeControls(String value) {
  if (!containsUnicodeControlCharacters(value)) {
    return UnicodeSanitizedText(value: value, hadControls: false);
  }
  final buffer = StringBuffer();
  for (final rune in value.runes) {
    if (!_unicodeControlCodePoints.contains(rune)) {
      buffer.writeCharCode(rune);
    }
  }
  return UnicodeSanitizedText(value: buffer.toString(), hadControls: true);
}

bool _containsUnicodeControls(String value, Set<int> codePoints) {
  for (final rune in value.runes) {
    if (codePoints.contains(rune)) {
      return true;
    }
  }
  return false;
}

const int _utf8OneByteMax = 0x7f;
const int _utf8TwoByteMax = 0x7ff;
const int _utf8ThreeByteMax = 0xffff;
const int _utf8OneByteLength = 1;
const int _utf8TwoByteLength = 2;
const int _utf8ThreeByteLength = 3;
const int _utf8FourByteLength = 4;

String? clampUtf8Value(String? value, {required int maxBytes}) {
  if (value == null || value.isEmpty) return value;
  final end = _utf8PrefixEnd(value, maxBytes);
  return end == value.length ? value : value.substring(0, end);
}

bool isWithinUtf8ByteLimit(String? value, {required int maxBytes}) {
  if (value == null || value.isEmpty) return true;
  return value.length <= maxBytes &&
      _utf8PrefixEnd(value, maxBytes) == value.length;
}

int utf8ByteLength(String value) {
  var count = 0;
  for (final rune in value.runes) {
    count += _utf8ByteLength(rune);
  }
  return count;
}

int _utf8PrefixEnd(String value, int maxBytes) {
  var bytes = 0;
  final runes = value.runes.iterator;
  while (runes.moveNext()) {
    bytes += _utf8ByteLength(runes.current);
    if (bytes > maxBytes) return runes.rawIndex;
  }
  return value.length;
}

int _utf8ByteLength(int rune) {
  if (rune <= _utf8OneByteMax) return _utf8OneByteLength;
  if (rune <= _utf8TwoByteMax) return _utf8TwoByteLength;
  if (rune <= _utf8ThreeByteMax) return _utf8ThreeByteLength;
  return _utf8FourByteLength;
}
