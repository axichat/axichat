// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/unicode_safety.dart';
import 'package:delta_ffi/delta_safe.dart';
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
}) => resolveEmailReplyRecipients(
  headers: headers,
  accountJid: accountJid,
  replyAll: true,
  sentByAccount: false,
);

List<String> resolveEmailReplyRecipients({
  required String headers,
  required String accountJid,
  required bool replyAll,
  required bool sentByAccount,
  Iterable<String> copiedAliases = const [],
}) {
  if (validatedEmailAddress(accountJid) == null ||
      !isWithinUtf8ByteLimit(headers, maxBytes: _emailRawHeadersMaxBytes - 1)) {
    throw const FormatException('Reply recipients are unavailable.');
  }
  final fields = <String, List<StringBuffer>>{};
  StringBuffer? current;
  for (final line in headers.replaceAll('\r\n', '\n').split('\n')) {
    if (line.isEmpty) break;
    if (line.startsWith(' ') || line.startsWith('\t')) {
      if (current == null) {
        throw const FormatException('Invalid folded mail header.');
      }
      current
        ..write(' ')
        ..write(line.trim());
      continue;
    }
    final separator = line.indexOf(':');
    if (separator <= 0) throw const FormatException('Invalid mail header.');
    final name = line.substring(0, separator).toLowerCase();
    current = StringBuffer(line.substring(separator + 1).trim());
    fields.putIfAbsent(name, () => []).add(current);
  }
  final List<StringBuffer> selected;
  if (sentByAccount) {
    selected = fields['to'] ?? const [];
  } else {
    final replyFields = fields.containsKey('reply-to')
        ? fields['reply-to']
        : fields['from'];
    if (replyFields == null ||
        replyFields.length != 1 ||
        replyFields.single.isEmpty) {
      throw const FormatException('Missing or ambiguous reply address.');
    }
    selected = replyFields;
  }
  final result = selected.expand(_mailboxAddresses).toSet();
  if (replyAll) {
    final copies = [if (!sentByAccount) ...?fields['to'], ...?fields['cc']];
    result.addAll(
      copies
          .expand(_mailboxAddresses)
          .where((address) => !copiedAliases.contains(address)),
    );
    result.removeWhere(
      (address) =>
          isOwnEmailDeliveryAddress(accountJid: accountJid, address: address),
    );
  }
  if (result.isEmpty) throw const FormatException('No other reply recipients.');
  return List<String>.unmodifiable(result);
}

List<String> _mailboxAddresses(StringBuffer value) {
  final addresses = <String>[];
  for (final mailbox in parseDeltaMailboxList(value.toString())) {
    final valid = validatedEmailAddress(mailbox);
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
  if (!isWithinUtf8ByteLimit(trimmed, maxBytes: _emailMimeTypeMaxBytes)) {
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
  final normalized = ContentType(
    contentType.primaryType.toLowerCase(),
    contentType.subType.toLowerCase(),
    parameters: contentType.parameters,
  ).toString();
  return isWithinUtf8ByteLimit(normalized, maxBytes: _emailMimeTypeMaxBytes)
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
