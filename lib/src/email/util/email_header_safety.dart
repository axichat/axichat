// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';
import 'dart:io';

import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/unicode_safety.dart';
import 'package:path/path.dart' as p;

final RegExp _emailHeaderCrlfPattern = RegExp(r'[\r\n]+');
final RegExp _emailFilenameSeparatorPattern = RegExp(r'[\\/]');
final RegExp _emailFilenameWhitespacePattern = RegExp(r'\s+');
final RegExp _emailFilenameUnsafePattern = RegExp(r'[^a-zA-Z0-9._() \[\]-]');
final RegExp _emailMimeTypePattern = RegExp(
  r'^[a-z0-9][a-z0-9!#$&^_.+-]*/[a-z0-9][a-z0-9!#$&^_.+-]*$',
);
const int emailHeaderMaxBytes = 998;
const int _emailAttachmentFilenameMaxBytes = 120;
const int _emailMimeTypeMaxBytes = 128;
const int _emailRawHeadersMaxBytes = 64 * 1024;
const String _emailAttachmentFilenameFallback = 'attachment';
const String _emailRawHeaderLineBreak = '\n';
const String _emailDeltaEmptySubjectSentinel = '\u2060';
final RegExp _emailRawHeaderLineBreakPattern = RegExp(r'\r\n?');

List<String> resolveEmailReplyAllRecipients({
  required String headers,
  required String accountJid,
}) {
  if (validatedAccountAddress(accountJid) == null ||
      utf8.encode(headers).length >= _emailRawHeadersMaxBytes) {
    throw const FormatException('Reply recipients are unavailable.');
  }
  final fields = <String, List<String>>{};
  String? name;
  for (final line in headers.replaceAll('\r\n', '\n').split('\n')) {
    if (line.isEmpty) break;
    if (line.startsWith(' ') || line.startsWith('\t')) {
      if (name == null) {
        throw const FormatException('Invalid folded mail header.');
      }
      final values = fields[name]!;
      values[values.length - 1] = '${values.last} ${line.trim()}';
      continue;
    }
    final separator = line.indexOf(':');
    if (separator <= 0) throw const FormatException('Invalid mail header.');
    name = line.substring(0, separator).toLowerCase();
    fields
        .putIfAbsent(name, () => [])
        .add(line.substring(separator + 1).trim());
  }
  final List<String> replyFields;
  if (fields.containsKey('reply-to')) {
    replyFields = fields['reply-to']!;
  } else if (fields.containsKey('from')) {
    replyFields = fields['from']!;
  } else {
    throw const FormatException('No reply address in mail headers.');
  }
  if (replyFields.length != 1 || replyFields.single.isEmpty) {
    throw const FormatException('Ambiguous mail reply address.');
  }
  final result = <String>{};
  for (final field in [...replyFields, ...?fields['to'], ...?fields['cc']]) {
    for (final address in _mailboxAddresses(field)) {
      if (!isOwnEmailDeliveryAddress(
        accountJid: accountJid,
        address: address,
      )) {
        result.add(address);
      }
    }
  }
  if (result.isEmpty) throw const FormatException('No other reply recipients.');
  return List<String>.unmodifiable(result);
}

List<String> _mailboxAddresses(String value) {
  final tokens = <({String value, int? opening, int? closing})>[];
  var token = StringBuffer();
  int? openingBracket;
  int? closingBracket;
  var quoted = false;
  var escaped = false;
  var angle = false;
  var comments = 0;
  for (final rune in value.runes) {
    final character = String.fromCharCode(rune);
    if (escaped) {
      if (comments == 0) token.write(character);
      escaped = false;
      continue;
    }
    if (character == '\\' && (quoted || comments > 0)) {
      escaped = true;
      if (comments == 0) token.write(character);
      continue;
    }
    if (!quoted && character == '(') {
      comments++;
      continue;
    }
    if (comments > 0) {
      if (character == ')') comments--;
      continue;
    }
    if (character == '"') quoted = !quoted;
    if (!quoted) {
      if (character == '<') {
        if (openingBracket != null) {
          throw const FormatException('Invalid mailbox brackets.');
        }
        openingBracket = token.length;
        angle = true;
      } else if (character == '>') {
        if (!angle) throw const FormatException('Invalid mailbox brackets.');
        closingBracket = token.length;
        angle = false;
      } else if (!angle && character == ',') {
        tokens.add((
          value: token.toString(),
          opening: openingBracket,
          closing: closingBracket,
        ));
        token = StringBuffer();
        openingBracket = null;
        closingBracket = null;
        continue;
      } else if (!angle &&
          (character == ':' || character == ';' || character == ')')) {
        throw const FormatException('Unsupported mailbox group syntax.');
      }
    }
    token.write(character);
  }
  if (quoted || angle || escaped || comments != 0) {
    throw const FormatException('Incomplete mailbox list.');
  }
  tokens.add((
    value: token.toString(),
    opening: openingBracket,
    closing: closingBracket,
  ));
  final addresses = <String>[];
  for (final token in tokens) {
    final String address;
    if (token.opening case final bracket?) {
      final end = token.closing;
      if (end == null || token.value.substring(end + 1).trim().isNotEmpty) {
        throw const FormatException('Invalid mailbox address.');
      }
      address = token.value.substring(bracket + 1, end).trim();
    } else {
      address = token.value.trim();
    }
    final valid = validatedAccountAddress(address);
    if (valid == null) throw const FormatException('Invalid mailbox address.');
    addresses.add(valid.toLowerCase());
  }
  return addresses;
}

String? sanitizeEmailHeaderValue(String? value) {
  return clampUtf8Value(
    _normalizeEmailHeaderValue(value),
    maxBytes: emailHeaderMaxBytes,
  );
}

bool isEmailSubjectWithinLimit(String? value) => isWithinUtf8ByteLimit(
  _normalizeEmailHeaderValue(value),
  maxBytes: emailHeaderMaxBytes,
);

String? _normalizeEmailHeaderValue(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  return trimmed.replaceAll(_emailHeaderCrlfPattern, '');
}

String? sanitizeEmailSenderDisplayName(String? value) {
  return clampUtf8Value(
    _normalizeEmailSenderDisplayName(value),
    maxBytes: emailHeaderMaxBytes,
  );
}

bool isEmailSenderDisplayNameWithinLimit(String? value) =>
    isWithinUtf8ByteLimit(
      _normalizeEmailSenderDisplayName(value),
      maxBytes: emailHeaderMaxBytes,
    );

String? _normalizeEmailSenderDisplayName(String? value) {
  if (value == null) return null;
  final sanitizedUnicode = sanitizeUnicodeControls(value).value;
  final sanitizedControls = StringBuffer();
  for (final rune in sanitizedUnicode.runes) {
    if (rune <= 0x1f || (rune >= 0x7f && rune <= 0x9f)) {
      sanitizedControls.writeCharCode(0x20);
    } else {
      sanitizedControls.writeCharCode(rune);
    }
  }
  return _normalizeEmailHeaderValue(sanitizedControls.toString());
}

String? sanitizeEmailSubjectValue(String? value) {
  final sanitized = sanitizeEmailHeaderValue(value);
  if (sanitized == _emailDeltaEmptySubjectSentinel) {
    return null;
  }
  return sanitized;
}

String subjectForDeltaCore(String? subject) {
  return sanitizeEmailSubjectValue(subject) ?? _emailDeltaEmptySubjectSentinel;
}

String sanitizeEmailAttachmentFilename(
  String? value, {
  String? fallbackPath,
  String fallbackName = _emailAttachmentFilenameFallback,
}) {
  final sanitized = sanitizeEmailHeaderValue(value);
  final fallbackCandidate = fallbackPath == null || fallbackPath.trim().isEmpty
      ? null
      : p.basename(fallbackPath.trim());
  final candidate = sanitized?.isNotEmpty == true
      ? sanitized!
      : (fallbackCandidate ?? '');
  final base = p.basename(candidate).trim();
  final stripped = base.replaceAll(_emailFilenameSeparatorPattern, '_');
  final collapsed = stripped
      .replaceAll(_emailFilenameWhitespacePattern, ' ')
      .trim();
  if (collapsed.isEmpty) {
    return fallbackName;
  }
  final safe = collapsed.replaceAll(_emailFilenameUnsafePattern, '_').trim();
  if (safe.isEmpty) {
    return fallbackName;
  }
  final clamped = clampUtf8Value(
    safe,
    maxBytes: _emailAttachmentFilenameMaxBytes,
  );
  if (clamped == null || clamped.trim().isEmpty) {
    return fallbackName;
  }
  return clamped;
}

String? sanitizeEmailMimeType(String? value) {
  if (value == null || value.runes.any((rune) => rune < 0x20 || rune == 0x7f)) {
    return null;
  }
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  if (utf8.encode(trimmed).length > _emailMimeTypeMaxBytes) {
    return null;
  }
  final ContentType contentType;
  try {
    contentType = ContentType.parse(trimmed);
  } on FormatException {
    return null;
  } on HttpException {
    return null;
  }
  if (!_emailMimeTypePattern.hasMatch(contentType.mimeType)) {
    return null;
  }
  final String normalized = ContentType(
    contentType.primaryType.toLowerCase(),
    contentType.subType.toLowerCase(),
    parameters: contentType.parameters,
  ).toString();
  return utf8.encode(normalized).length <= _emailMimeTypeMaxBytes
      ? normalized
      : null;
}

String? sanitizeRawEmailHeaders(String? value) {
  if (value == null) return null;
  final normalized = value.replaceAll(
    _emailRawHeaderLineBreakPattern,
    _emailRawHeaderLineBreak,
  );
  final trimmed = normalized.trim();
  if (trimmed.isEmpty) return null;
  final clamped = clampUtf8Value(trimmed, maxBytes: _emailRawHeadersMaxBytes);
  if (clamped == null || clamped.trim().isEmpty) return null;
  return clamped;
}
