// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';
import 'dart:io';

import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/unicode_safety.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;
import 'package:punycoder/punycoder.dart' as idn;
import 'package:unorm_dart/unorm_dart.dart' as unorm;

String xmppDomainToAscii(String raw) {
  var domain = raw.trim().toLowerCase();
  if (domain.isEmpty) {
    throw const FormatException('The XMPP domain is empty.');
  }
  if (utf8.encode(domain).length > 1023) {
    throw const FormatException('The XMPP domain exceeds its length limit.');
  }

  if (domain.endsWith('.')) {
    domain = domain.substring(0, domain.length - 1);
  }
  if (domain.isEmpty) {
    throw const FormatException('The XMPP domain is empty.');
  }

  final bracketedAddress = domain.startsWith('[') && domain.endsWith(']')
      ? domain.substring(1, domain.length - 1)
      : null;
  if (bracketedAddress != null) {
    final address = InternetAddress.tryParse(bracketedAddress);
    if (address == null || address.type != InternetAddressType.IPv6) {
      throw const FormatException('Invalid bracketed XMPP IP address.');
    }
    return address.address;
  }
  final address = InternetAddress.tryParse(domain);
  if (address != null) {
    return address.address;
  }
  if (domain.runes.any((rune) => rune > 0x7f)) {
    throw const FormatException(
      'Unicode XMPP domains are not supported; use an ASCII A-label.',
    );
  }

  for (final label in domain.split('.')) {
    if (label.isEmpty) {
      throw const FormatException('The XMPP domain contains an empty label.');
    }
    if (label.length > 63) {
      throw const FormatException('An XMPP domain label exceeds 63 octets.');
    }
    if (!RegExp(r'^[a-z0-9-]+$').hasMatch(label) ||
        label.startsWith('-') ||
        label.endsWith('-')) {
      throw const FormatException(
        'The XMPP domain contains an invalid ASCII label.',
      );
    }
    if (label.startsWith('xn--')) {
      final payload = label.substring(4);
      if (payload.isEmpty || payload.startsWith('-') || payload.endsWith('-')) {
        throw const FormatException(
          'The XMPP domain contains an invalid A-label.',
        );
      }
    } else if (label.length >= 4 && label[2] == '-' && label[3] == '-') {
      throw const FormatException(
        'The XMPP domain contains a reserved label prefix.',
      );
    }
  }

  if (domain.length > 253) {
    throw const FormatException('The XMPP domain exceeds its length limit.');
  }
  return domain;
}

String? normalizeAddress(String? raw) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return trimmed;
}

String? normalizedAddressValue(String? raw) {
  final normalized = normalizeAddress(raw);
  return normalized?.toLowerCase();
}

String normalizedAddressValueOrEmpty(String? raw) {
  return normalizedAddressValue(raw) ?? '';
}

mox.JID? parseJid(String? raw) {
  final normalized = normalizeAddress(raw);
  if (normalized == null) return null;
  try {
    return mox.JID.fromString(normalized);
  } on ArgumentError {
    return null;
  } on Exception {
    return null;
  }
}

mox.JID? normalizedBlockJid(String raw) {
  final jid = parseJid(raw);
  if (jid == null || jid.domain.isEmpty) return null;
  return mox.JID(
    jid.local.toLowerCase(),
    jid.domain.toLowerCase(),
    jid.resource,
  );
}

Set<String> matchingXmppBlockRules(String sender) {
  final jid = normalizedBlockJid(sender);
  if (jid == null) return {};
  return {jid.toString(), jid.toBare().toString(), jid.domain};
}

mox.JID parseJidOrThrow(String raw) {
  final normalized = normalizeAddress(raw);
  if (normalized == null) {
    throw const FormatException('Empty JID');
  }
  return mox.JID.fromString(normalized);
}

String? bareAddress(String? raw) {
  final normalized = normalizeAddress(raw);
  if (normalized == null) return null;
  final parsed = parseJid(normalized);
  if (parsed == null) {
    return _stripResource(normalized);
  }
  return parsed.toBare().toString();
}

String? bareAddressValue(String? raw) {
  if (raw == null) return null;
  final index = raw.indexOf('/');
  if (index == -1) return raw;
  return raw.substring(0, index);
}

String? normalizedBareAddressValue(String? raw) {
  final normalized = normalizeAddress(raw);
  if (normalized == null) return null;
  final parsed = parseJid(normalized);
  if (parsed == null) {
    return normalized.toLowerCase();
  }
  return parsed.toBare().toString().toLowerCase();
}

String linkedDirectChatStorageId({
  required String accountJid,
  required String peerJid,
}) {
  final normalizedAccountJid = validatedBareAddress(accountJid)?.toLowerCase();
  final normalizedPeerJid = validatedBareAddress(peerJid)?.toLowerCase();
  if (normalizedAccountJid == null || normalizedPeerJid == null) {
    throw const FormatException(
      'A linked direct chat requires valid account and peer JIDs.',
    );
  }
  final encoded = base64Url
      .encode(utf8.encode('$normalizedAccountJid\u0000$normalizedPeerJid'))
      .replaceAll('=', '');
  return 'linked:$encoded';
}

bool isAxiImServerAnnouncementJid(String? jid) {
  return normalizedAddressValue(jid) == EndpointConfig.axiImDomain;
}

String? validatedBareAddress(String? raw, {int? maxBytes}) {
  final normalized = normalizeAddress(raw);
  if (normalized == null) return null;
  if (maxBytes != null &&
      !isWithinUtf8ByteLimit(normalized, maxBytes: maxBytes)) {
    return null;
  }
  final parsed = parseJid(normalized);
  if (parsed == null) return null;
  return parsed.toBare().toString();
}

String? validatedRosterAddress(String? raw) {
  final jid = parseJid(raw);
  if (jid == null || jid.domain.isEmpty || jid.resource.isNotEmpty) return null;
  return jid.toString();
}

String? validatedAccountAddress(String? raw) {
  final parsed = parseJid(raw);
  if (parsed == null ||
      parsed.local.isEmpty ||
      parsed.domain.isEmpty ||
      parsed.domain.trim() != parsed.domain ||
      parsed.resource.isNotEmpty ||
      parsed.local.codeUnits.any((unit) => unit <= 0x20 || unit == 0x7f) ||
      RegExp(r'''["&'/:<>@]''').hasMatch(parsed.local)) {
    return null;
  }
  try {
    xmppDomainToAscii(parsed.domain);
    return parsed.toString();
  } on FormatException {
    return null;
  }
}

String? validatedEmailAddress(String? raw) {
  final address = normalizeAddress(raw);
  if (address == null ||
      address.codeUnits.any((unit) => unit <= 0x20 || unit == 0x7f) ||
      RegExp(r'\s').hasMatch(address)) {
    return null;
  }
  final parts = addressAutocompleteParts(address);
  if (parts == null ||
      RegExp(r'''[\s"(),:;<>@\[\]\\]''').hasMatch(parts.localPart) ||
      parts.localPart.startsWith('.') ||
      parts.localPart.endsWith('.') ||
      parts.localPart.contains('..')) {
    return null;
  }
  try {
    _emailDomainToAscii(parts.domainPart);
    return address;
  } on FormatException {
    return null;
  }
}

String? emailDeliveryAddress(String? raw) {
  final parts = addressAutocompleteParts(validatedEmailAddress(raw));
  if (parts == null) return null;
  return '${parts.localPart}@${parts.domainPart.toLowerCase()}';
}

bool sameEmailDeliveryAddress(String? left, String? right) {
  final address = emailDeliveryAddress(left);
  return address != null && address == emailDeliveryAddress(right);
}

String _emailDomainToAscii(String domain) {
  if (domain.startsWith('[') || InternetAddress.tryParse(domain) != null) {
    return xmppDomainToAscii(domain);
  }
  if (utf8.encode(domain).length > 1023) {
    throw const FormatException('The email domain exceeds its length limit.');
  }
  final normalizedDomain = unorm.nfc(domain.toLowerCase());
  for (final label in normalizedDomain.split(
    RegExp(r'[.\u3002\uFF0E\uFF61]'),
  )) {
    final runes = label.runes.toList(growable: false);
    if (label.startsWith('-') ||
        label.endsWith('-') ||
        (runes.length >= 4 &&
            runes[2] == 0x2d &&
            runes[3] == 0x2d &&
            (runes.any((rune) => rune > 0x7f) ||
                !label.toLowerCase().startsWith('xn--')))) {
      throw const FormatException(
        'The email domain contains an invalid label.',
      );
    }
  }
  final ascii = idn.domainToAscii(normalizedDomain);
  if (ascii.isEmpty) {
    throw const FormatException('The email domain is empty.');
  }
  return ascii.endsWith('.') ? ascii.substring(0, ascii.length - 1) : ascii;
}

const axiMucServiceHost = 'conference.axi.im';

String? xmppMucServiceHostForAccount(String? accountJid) {
  final domain = parseJid(accountJid)?.domain.trim().toLowerCase();
  return domain == null || domain.isEmpty ? null : 'conference.$domain';
}

bool isXmppMucServiceAddress(String? address, {String? accountJid}) {
  final domain = parseJid(address)?.domain.trim().toLowerCase();
  return domain != null &&
      (domain == axiMucServiceHost ||
          domain == xmppMucServiceHostForAccount(accountJid));
}

String? validatedMucRoomAddress(String? raw) {
  final parsed = parseJid(raw);
  if (parsed == null ||
      parsed.local.isEmpty ||
      parsed.domain.isEmpty ||
      parsed.domain.trim() != parsed.domain ||
      parsed.resource.isNotEmpty ||
      parsed.local.codeUnits.any((unit) => unit <= 0x20 || unit == 0x7f) ||
      RegExp(r'''["&'/:<>@]''').hasMatch(parsed.local)) {
    return null;
  }
  try {
    final domain = xmppDomainToAscii(parsed.domain);
    return mox.JID(parsed.local, domain, '').toString();
  } on FormatException {
    return null;
  }
}

String? fullAddress(String? raw) {
  final normalized = normalizeAddress(raw);
  if (normalized == null) return null;
  final parsed = parseJid(normalized);
  return parsed?.toString() ?? normalized;
}

String? fullAddressLower(String? raw) {
  final resolved = fullAddress(raw);
  return resolved?.toLowerCase();
}

String? normalizedAddressKey(String? raw) {
  final normalized = normalizeAddress(raw);
  if (normalized == null) return null;
  final parsed = parseJid(normalized);
  if (parsed != null) {
    return parsed.toBare().toString().toLowerCase();
  }
  final bare = bareAddressValue(normalized) ?? normalized;
  return bare.toLowerCase();
}

String normalizedAddressKeyOrEmpty(String? raw) {
  return normalizedAddressKey(raw) ?? '';
}

bool sameNormalizedAddressValue(String? a, String? b) {
  final left = normalizedAddressValue(a);
  final right = normalizedAddressValue(b);
  if (left == null || right == null) return false;
  return left == right;
}

bool sameBareAddress(String? a, String? b) {
  final left = normalizedAddressKey(a);
  final right = normalizedAddressKey(b);
  if (left == null || right == null) return false;
  return left == right;
}

bool sameFullAddress(String? a, String? b) {
  final left = fullAddressLower(a);
  final right = fullAddressLower(b);
  if (left == null || right == null) return false;
  return left == right;
}

bool isValidAddress(String? raw, {int? maxBytes}) {
  return validatedBareAddress(raw, maxBytes: maxBytes) != null;
}

String? displaySafeAddress(String? raw, {bool includeResource = false}) {
  final normalized = normalizeAddress(raw);
  if (normalized == null) return null;
  final value = includeResource
      ? fullAddress(normalized)
      : bareAddress(normalized);
  final fallback = value ?? normalized;
  return sanitizeUnicodeControls(fallback).value;
}

String? normalizedOccupantId(String? raw) {
  final normalized = normalizeAddress(raw);
  if (normalized == null) return null;
  final parsed = parseJid(normalized);
  if (parsed == null) {
    return normalized;
  }
  final bare = parsed.toBare().toString().toLowerCase();
  final resource = parsed.resource.trim();
  if (resource.isEmpty) {
    return bare;
  }
  return '$bare/${resource.toLowerCase()}';
}

String? addressLocalPart(String? raw) {
  final parsed = parseJid(raw);
  if (parsed != null) {
    return parsed.local.trim();
  }
  final normalized = normalizeAddress(raw);
  if (normalized == null) return null;
  final atIndex = normalized.indexOf('@');
  if (atIndex == -1) return null;
  return normalized.substring(0, atIndex).trim();
}

String? addressDisplayLabel(String? raw) {
  final parsed = parseJid(raw);
  if (parsed != null) {
    final local = parsed.local.trim();
    if (local.isNotEmpty) {
      return local;
    }
    final bare = parsed.toBare().toString().trim();
    if (bare.toLowerCase() == EndpointConfig.defaultDomain.toLowerCase()) {
      return bare;
    }
    return null;
  }
  final normalized = normalizeAddress(raw);
  if (normalized?.toLowerCase() == EndpointConfig.defaultDomain.toLowerCase()) {
    return normalized;
  }
  return null;
}

String? addressDomainPart(String? raw) {
  final normalized = normalizeAddress(raw);
  if (normalized == null || !normalized.contains('@')) {
    return null;
  }
  final parts = normalized.split('@');
  if (parts.length != 2) {
    return null;
  }
  final domain = parts.last.trim();
  return domain.isEmpty ? null : domain;
}

({String localPart, String domainPart})? addressAutocompleteParts(String? raw) {
  final normalized = normalizeAddress(raw);
  if (normalized == null) return null;
  final atIndex = normalized.indexOf('@');
  if (atIndex <= 0) return null;
  final localPart = normalized.substring(0, atIndex).trim();
  if (localPart.isEmpty) return null;
  final domainPart = normalized.substring(atIndex + 1).trim();
  return (localPart: localPart, domainPart: domainPart);
}

String? addressResourcePart(String? raw) {
  final parsed = parseJid(raw);
  if (parsed == null) return null;
  final resource = parsed.resource.trim();
  return resource.isEmpty ? null : resource;
}

bool isAxiJid(String? raw, {String? axiDomain}) {
  return _isAxiJidInternal(raw, axiDomain: axiDomain);
}

bool isAxiImAccountAddress(String address) {
  final domain = addressDomainPart(address);
  if (domain == null) return false;
  try {
    return _emailDomainToAscii(domain) == EndpointConfig.axiImDomain;
  } on FormatException {
    return false;
  }
}

bool isOwnEmailDeliveryAddress({
  required String accountJid,
  required String address,
}) {
  final account = addressAutocompleteParts(validatedEmailAddress(accountJid));
  final candidate = addressAutocompleteParts(validatedEmailAddress(address));
  if (account == null || candidate == null) return false;
  final domain = _emailDomainToAscii(account.domainPart);
  if (_emailDomainToAscii(candidate.domainPart) != domain) return false;
  final local = account.localPart.toLowerCase();
  final incoming = candidate.localPart.toLowerCase();
  if (incoming == local) return true;
  if (domain != EndpointConfig.axiImDomain) return false;
  final tagStart = incoming.indexOf('+', incoming.startsWith('+') ? 1 : 0);
  return tagStart > 0 &&
      tagStart < incoming.length - 1 &&
      incoming.substring(0, tagStart) == local;
}

bool isEmailSubaddressOf(String address, {required String mailbox}) =>
    emailSubaddressTag(address, mailbox: mailbox) != null;

String? emailSubaddressTag(String address, {required String mailbox}) {
  final owner = addressAutocompleteParts(validatedEmailAddress(mailbox));
  final candidate = addressAutocompleteParts(validatedEmailAddress(address));
  if (owner == null || candidate == null) return null;
  if (_emailDomainToAscii(owner.domainPart) !=
      _emailDomainToAscii(candidate.domainPart)) {
    return null;
  }
  final tagPrefix = '${owner.localPart.toLowerCase()}+';
  final localPart = candidate.localPart.toLowerCase();
  if (!localPart.startsWith(tagPrefix) ||
      localPart.length == tagPrefix.length) {
    return null;
  }
  return localPart.substring(tagPrefix.length);
}

bool _isAxiJidInternal(String? raw, {String? axiDomain}) {
  final targetDomain = _normalizeDomain(axiDomain);
  if (targetDomain == null) return false;
  final domain = _domainFromBare(raw);
  if (domain == null) return false;
  return domain == targetDomain;
}

String? _normalizeDomain(String? domain) {
  final resolved = domain ?? EndpointConfig.axiImDomain;
  final trimmed = resolved.trim().toLowerCase();
  return trimmed.isEmpty ? null : trimmed;
}

String? _domainFromBare(String? raw) {
  final bare = bareAddress(raw);
  if (bare == null) return null;
  final domain = addressDomainPart(bare)?.toLowerCase();
  return domain == null || domain.isEmpty ? null : domain;
}

String _stripResource(String raw) {
  final index = raw.indexOf('/');
  if (index == -1) return raw;
  final bare = raw.substring(0, index).trim();
  return bare.isEmpty ? raw : bare;
}

extension EndpointConfigValidation on EndpointConfig {
  void validateForSubmission() {
    if (domain.trim() != domain) {
      throw const FormatException(
        'The account domain contains surrounding whitespace.',
      );
    }
    if (domain.endsWith('.')) {
      throw const FormatException('The account domain ends with a dot.');
    }
    xmppDomainToAscii(domain);
    for (final port in [imapPort, smtpPort, apiPort]) {
      if (port < 1 || port > 65535) {
        throw const FormatException(
          'The server port is outside its valid range.',
        );
      }
    }
    for (final host in [imapHost, smtpHost]) {
      if (host != null && host.trim().isNotEmpty) {
        xmppDomainToAscii(host);
      }
    }
  }
}

extension AddressStringExtensions on String {
  String? get normalizedJid => normalizeAddress(this);

  String? get bareJid => bareAddress(this);

  String? validatedBareJid({required int maxBytes}) =>
      validatedBareAddress(this, maxBytes: maxBytes);

  String? get normalizedJidKey => normalizedAddressKey(this);

  bool sameBare(String? other) => sameBareAddress(this, other);

  bool sameFull(String? other) => sameFullAddress(this, other);

  bool get isValidJid => isValidAddress(this);

  bool get isAxiJid => _isAxiJidInternal(this);

  String? get displaySafeJid => displaySafeAddress(this);

  mox.JID toJid() => parseJidOrThrow(this);
}

extension NullableAddressExtensions on String? {
  String? get normalizedJid => normalizeAddress(this);

  String? get bareJid => bareAddress(this);

  String? get normalizedJidKey => normalizedAddressKey(this);

  String? get displaySafeJid => displaySafeAddress(this);

  bool sameBare(String? other) => sameBareAddress(this, other);

  bool sameFull(String? other) => sameFullAddress(this, other);
}
