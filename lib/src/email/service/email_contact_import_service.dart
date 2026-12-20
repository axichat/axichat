// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';
import 'dart:io';

import 'package:axichat/src/common/export_file_saver.dart';

import 'dart:typed_data';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/email/service/delta_chat_exception.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:path/path.dart' as p;

const int _byteOrderMark = 0xfeff;
const int _utf16CodeUnitSize = 2;
const List<int> _utf8BomBytes = <int>[0xef, 0xbb, 0xbf];
const List<int> _utf16LeBomBytes = <int>[0xff, 0xfe];
const List<int> _utf16BeBomBytes = <int>[0xfe, 0xff];
const int _startIndex = 0;
const int _nextIndex = 1;
const int _headerRowIndex = 0;
const int _firstDataRowIndex = 1;
const int _vcardLastNameIndex = 0;
const int _vcardFirstNameIndex = 1;
const int _vcardAdditionalNameIndex = 2;
const int _vcardPrefixIndex = 3;
const int _vcardSuffixIndex = 4;
const int _maxImportBytes = 5 * 1024 * 1024;
const int _maxContactCount = 5000;
const String _csvDelimiter = ',';
const String _csvAlternateDelimiter = ';';
const String _csvQuote = '"';
const String _lineFeed = '\n';
const String _carriageReturn = '\r';
const String _extensionDelimiter = '.';
const String _vcardGroupDelimiter = '.';
const String _emptyValue = '';
const String _spaceValue = ' ';
const String _tabValue = '\t';
const String _angleBracketOpen = '<';
const String _angleBracketClose = '>';
const String _emailAtSymbol = '@';
const String _dotValue = '.';
const String _vcardBeginKey = 'BEGIN:VCARD';
const String _vcardEndKey = 'END:VCARD';
const String _vcardFullNameKey = 'FN';
const String _vcardNameKey = 'N';
const String _vcardEmailKey = 'EMAIL';
const String _vcardImppKey = 'IMPP';
const String _vcardJabberKey = 'X-JABBER';
const String _vcardXmppKey = 'X-XMPP';
const String _vcardJabberIdKey = 'JABBERID';
const String _vcardValueDelimiter = ':';
const String _vcardNameSeparator = ';';
const String _mailtoPrefix = 'mailto:';
const String _xmppPrefix = 'xmpp:';
const String _emailHeaderToken = 'email';
const String _emailHeaderTypeToken = 'type';
const String _xmppHeaderToken = 'xmpp';
const String _imppHeaderToken = 'impp';
const String _jidHeaderToken = 'jid';
const String _jabberHeaderToken = 'jabber';
const String _headerNameKey = 'name';
const String _headerFullNameKey = 'fullname';
const String _headerDisplayNameKey = 'displayname';
const String _headerFileAsKey = 'fileas';
const String _headerFirstNameKey = 'firstname';
const String _headerGivenNameKey = 'givenname';
const String _headerFirstKey = 'first';
const String _headerMiddleNameKey = 'middlename';
const String _headerAdditionalNameKey = 'additionalname';
const String _headerMiddleKey = 'middle';
const String _headerLastNameKey = 'lastname';
const String _headerFamilyNameKey = 'familyname';
const String _headerSurnameKey = 'surname';
const String _headerLastKey = 'last';
const String _headerNicknameKey = 'nickname';
const String _headerShortNameKey = 'shortname';
const String _headerNickKey = 'nick';
const String _newlinePattern = r'\r\n|\n|\r';
const String _vcardEmailSplitPattern = r'[,;]';

final RegExp _lineSplitExpression = RegExp(_newlinePattern);
final RegExp _vcardEmailSplitExpression = RegExp(_vcardEmailSplitPattern);
final RegExp _headerSanitizer = RegExp(r'[^a-z0-9]');

const Set<String> _fullNameHeaderKeys = <String>{
  _headerNameKey,
  _headerFullNameKey,
  _headerDisplayNameKey,
  _headerFileAsKey,
};

const Set<String> _firstNameHeaderKeys = <String>{
  _headerFirstNameKey,
  _headerGivenNameKey,
  _headerFirstKey,
};

const Set<String> _middleNameHeaderKeys = <String>{
  _headerMiddleNameKey,
  _headerAdditionalNameKey,
  _headerMiddleKey,
};

const Set<String> _lastNameHeaderKeys = <String>{
  _headerLastNameKey,
  _headerFamilyNameKey,
  _headerSurnameKey,
  _headerLastKey,
};

const Set<String> _nicknameHeaderKeys = <String>{
  _headerNicknameKey,
  _headerShortNameKey,
  _headerNickKey,
};

const String _csvExtension = 'csv';
const String _vcardExtension = 'vcf';
const String _vcardAlternateExtension = 'vcard';
const int _emptyCount = 0;
const List<String> _csvExtensions = <String>[_csvExtension];
const List<String> _vcardExtensions = <String>[
  _vcardExtension,
  _vcardAlternateExtension,
];

enum EmailContactImportFormat { gmail, outlook, yahoo, genericCsv, vcard }

extension EmailContactImportFormatMetadata on EmailContactImportFormat {
  bool get isVcard => this == EmailContactImportFormat.vcard;

  bool get isCsv => !isVcard;

  List<String> get allowedExtensions =>
      isVcard ? _vcardExtensions : _csvExtensions;
}

enum EmailContactImportFailureReason {
  noEmailAccount,
  emptyFile,
  readFailure,
  fileTooLarge,
  unsupportedFileType,
  noContacts,
  tooManyContacts,
  importFailed,
}

class EmailContactImportContact {
  const EmailContactImportContact({required this.address, this.displayName});

  final String address;
  final String? displayName;
}

class EmailContactImportSummary {
  const EmailContactImportSummary({
    required this.total,
    required this.imported,
    required this.duplicates,
    required this.invalid,
    required this.failed,
  });

  final int total;
  final int imported;
  final int duplicates;
  final int invalid;
  final int failed;

  int get skipped => duplicates + invalid + failed;

  bool get hasFailures => failed > _emptyCount;

  bool get hasImported => imported > _emptyCount;
}

sealed class EmailContactImportException implements Exception {
  const EmailContactImportException();

  @override
  String toString() => runtimeType.toString();
}

final class EmailContactImportNoEmailAccountException
    extends EmailContactImportException {
  const EmailContactImportNoEmailAccountException();
}

final class EmailContactImportEmptyFileException
    extends EmailContactImportException {
  const EmailContactImportEmptyFileException();
}

final class EmailContactImportReadFailureException
    extends EmailContactImportException {
  const EmailContactImportReadFailureException();
}

final class EmailContactImportFileTooLargeException
    extends EmailContactImportException {
  const EmailContactImportFileTooLargeException();
}

final class EmailContactImportUnsupportedFileTypeException
    extends EmailContactImportException {
  const EmailContactImportUnsupportedFileTypeException();
}

final class EmailContactImportNoContactsException
    extends EmailContactImportException {
  const EmailContactImportNoContactsException();
}

final class EmailContactImportTooManyContactsException
    extends EmailContactImportException {
  const EmailContactImportTooManyContactsException();
}

final class EmailContactImportFailedException
    extends EmailContactImportException {
  const EmailContactImportFailedException();
}

class EmailContactImportService {
  const EmailContactImportService({required EmailService emailService})
    : _emailService = emailService;

  final EmailService _emailService;

  Future<EmailContactImportSummary> importContacts({
    required File file,
    required EmailContactImportFormat format,
    void Function(ExportStage, int?, int?)? onProgress,
  }) async {
    if (!_emailService.hasActiveSession) {
      throw const EmailContactImportNoEmailAccountException();
    }
    _validateFileExtension(file, format: format);
    onProgress?.call(ExportStage.reading, null, null);
    final content = await _readFile(file, onProgress);
    if (content.trim().isEmpty) {
      throw const EmailContactImportEmptyFileException();
    }
    final contacts = _parseContacts(content, format: format);
    if (contacts.isEmpty) {
      throw const EmailContactImportNoContactsException();
    }
    return _importContacts(contacts, onProgress);
  }

  void _validateFileExtension(
    File file, {
    required EmailContactImportFormat format,
  }) {
    final extension = p.extension(file.path).toLowerCase();
    if (extension.isEmpty) {
      return;
    }
    final normalizedExtension = extension.startsWith(_extensionDelimiter)
        ? extension.substring(_nextIndex)
        : extension;
    if (!format.allowedExtensions.contains(normalizedExtension)) {
      throw const EmailContactImportUnsupportedFileTypeException();
    }
  }

  Future<String> _readFile(
    File file,
    void Function(ExportStage, int?, int?)? onProgress,
  ) async {
    try {
      final length = await file.length();
      if (length > _maxImportBytes) {
        throw const EmailContactImportFileTooLargeException();
      }
      final List<int> bytes = await file.readAsBytes();
      onProgress?.call(ExportStage.decoding, null, null);
      final content = _decodeFileBytes(bytes);
      return _stripBom(content);
    } on EmailContactImportException {
      rethrow;
    } on FileSystemException {
      throw const EmailContactImportReadFailureException();
    } on FormatException {
      throw const EmailContactImportReadFailureException();
    }
  }

  String _decodeFileBytes(List<int> bytes) {
    if (bytes.isEmpty) {
      return _emptyValue;
    }
    if (_startsWithBytes(bytes, _utf8BomBytes)) {
      return utf8.decode(bytes.sublist(_utf8BomBytes.length));
    }
    if (_startsWithBytes(bytes, _utf16LeBomBytes)) {
      return _decodeUtf16(
        bytes.sublist(_utf16LeBomBytes.length),
        Endian.little,
      );
    }
    if (_startsWithBytes(bytes, _utf16BeBomBytes)) {
      return _decodeUtf16(bytes.sublist(_utf16BeBomBytes.length), Endian.big);
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  bool _startsWithBytes(List<int> bytes, List<int> prefix) {
    if (bytes.length < prefix.length) {
      return false;
    }
    for (var index = _startIndex; index < prefix.length; index += _nextIndex) {
      if (bytes[index] != prefix[index]) {
        return false;
      }
    }
    return true;
  }

  String _decodeUtf16(List<int> bytes, Endian endian) {
    if (bytes.isEmpty) {
      return _emptyValue;
    }
    final length = bytes.length - (bytes.length % _utf16CodeUnitSize);
    if (length <= _startIndex) {
      return _emptyValue;
    }
    final data = Uint8List.fromList(bytes.sublist(_startIndex, length));
    final byteData = ByteData.sublistView(data);
    final codeUnitCount = length ~/ _utf16CodeUnitSize;
    final codeUnits = List<int>.filled(codeUnitCount, _startIndex);
    for (var index = _startIndex; index < codeUnitCount; index += _nextIndex) {
      final offset = index * _utf16CodeUnitSize;
      codeUnits[index] = byteData.getUint16(offset, endian);
    }
    return String.fromCharCodes(codeUnits);
  }

  String _stripBom(String content) {
    if (content.isEmpty) {
      return content;
    }
    if (content.codeUnitAt(_startIndex) == _byteOrderMark) {
      return content.substring(_nextIndex);
    }
    return content;
  }

  List<EmailContactImportContact> _parseContacts(
    String content, {
    required EmailContactImportFormat format,
  }) {
    if (format.isVcard) {
      return _parseVcardContacts(content);
    }
    return _parseCsvContacts(content);
  }

  void _enforceContactLimit(int count) {
    if (count > _maxContactCount) {
      throw const EmailContactImportTooManyContactsException();
    }
  }

  List<EmailContactImportContact> _parseCsvContacts(String content) {
    final delimiter = _detectCsvDelimiter(content);
    final rows = _CsvParser(delimiter: delimiter).parse(content);
    if (rows.isEmpty) {
      return const <EmailContactImportContact>[];
    }
    final headers = rows[_headerRowIndex];
    final headerMap = _CsvHeaderMap.fromHeaders(headers);
    if (headerMap.emailIndices.isEmpty) {
      return _parseHeaderlessCsvContacts(rows);
    }
    final contacts = <EmailContactImportContact>[];
    for (
      var index = _firstDataRowIndex;
      index < rows.length;
      index += _nextIndex
    ) {
      final row = rows[index];
      final displayName = headerMap.displayNameFor(row);
      for (final int emailIndex in headerMap.emailIndices) {
        final email = _fieldAt(row, emailIndex);
        if (email == null) {
          continue;
        }
        final candidates = _extractEmailCandidates(
          email,
          xmpp: const [
            _jidHeaderToken,
            _jabberHeaderToken,
            _xmppHeaderToken,
          ].any(headers[emailIndex].toLowerCase().contains),
        );
        if (candidates.isEmpty) {
          continue;
        }
        for (final String candidate in candidates) {
          contacts.add(
            EmailContactImportContact(
              address: candidate,
              displayName: displayName,
            ),
          );
          _enforceContactLimit(contacts.length);
        }
      }
    }
    return contacts;
  }

  List<EmailContactImportContact> _parseHeaderlessCsvContacts(
    List<List<String>> rows,
  ) {
    final contacts = <EmailContactImportContact>[];
    for (final List<String> row in rows) {
      final parsed = _parseHeaderlessRow(row);
      if (parsed.emails.isEmpty) {
        continue;
      }
      for (final String email in parsed.emails) {
        contacts.add(
          EmailContactImportContact(
            address: email,
            displayName: parsed.displayName,
          ),
        );
        _enforceContactLimit(contacts.length);
      }
    }
    return contacts;
  }

  _HeaderlessRowParseResult _parseHeaderlessRow(List<String> row) {
    final emails = <String>[];
    final nameParts = <String>[];
    for (final String value in row) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final bracketed = _extractBracketedEmail(trimmed);
      if (bracketed != null) {
        final resolved = _filterEmailCandidates(
          _extractEmailCandidates(bracketed),
        );
        if (resolved.isNotEmpty) {
          emails.addAll(resolved);
          final nameCandidate = trimmed
              .substring(_startIndex, trimmed.indexOf(_angleBracketOpen))
              .trim();
          if (nameCandidate.isNotEmpty) {
            nameParts.add(nameCandidate);
          }
          continue;
        }
      }
      final candidates = _extractEmailCandidates(trimmed);
      final resolved = _filterEmailCandidates(candidates);
      if (resolved.isNotEmpty) {
        emails.addAll(resolved);
        continue;
      }
      nameParts.add(trimmed);
    }
    final displayName = nameParts.isEmpty ? null : nameParts.first;
    return _HeaderlessRowParseResult(emails: emails, displayName: displayName);
  }

  List<String> _extractEmailCandidates(String value, {bool xmpp = false}) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return const <String>[];
    }
    final bracketed = _extractBracketedEmail(trimmed);
    final candidate = bracketed ?? trimmed;
    final Iterable<String> parts = candidate.split(_vcardEmailSplitExpression);
    return parts
        .map((part) => _normalizeImportedContactAddress(part, xmpp: xmpp))
        .where((part) => part.isNotEmpty)
        .toList();
  }

  String? _extractBracketedEmail(String value) {
    final start = value.indexOf(_angleBracketOpen);
    if (start < _startIndex) {
      return null;
    }
    final end = value.indexOf(_angleBracketClose, start + _nextIndex);
    if (end <= start) {
      return null;
    }
    return value.substring(start + _nextIndex, end);
  }

  String _stripAddressScheme(String value) {
    final trimmed = value.trim();
    final normalized = trimmed.toLowerCase();
    if (normalized.startsWith(_mailtoPrefix)) {
      return trimmed.substring(_mailtoPrefix.length);
    }
    if (normalized.startsWith(_xmppPrefix)) {
      return trimmed.substring(_xmppPrefix.length);
    }
    return trimmed;
  }

  String _normalizeImportedContactAddress(String value, {bool xmpp = false}) {
    final normalized = value.trim().toLowerCase();
    final stripped = _stripAddressScheme(value);
    final queryIndex = stripped.indexOf('?');
    final withoutQuery =
        queryIndex < _startIndex ||
            (!normalized.startsWith(_mailtoPrefix) &&
                !normalized.startsWith(_xmppPrefix))
        ? stripped
        : stripped.substring(_startIndex, queryIndex);
    if (xmpp || normalized.startsWith(_xmppPrefix)) {
      return normalizedAddressValueOrEmpty(validatedBareAddress(withoutQuery));
    }
    return normalizedAddressValueOrEmpty(withoutQuery);
  }

  List<String> _filterEmailCandidates(Iterable<String> candidates) {
    final resolved = <String>[];
    for (final String candidate in candidates) {
      final normalized = _normalizeImportedContactAddress(candidate);
      if (normalized.isEmpty) {
        continue;
      }
      if (_looksLikeEmail(normalized)) {
        resolved.add(normalized);
      }
    }
    return resolved;
  }

  bool _looksLikeEmail(String value) {
    final normalized = _normalizeImportedContactAddress(value);
    if (normalized.isEmpty) {
      return false;
    }
    if (normalized.isValidEmailAddress) {
      return true;
    }
    final atIndex = normalized.indexOf(_emailAtSymbol);
    if (atIndex <= _startIndex || atIndex >= normalized.length - _nextIndex) {
      return false;
    }
    final dotIndex = normalized.indexOf(_dotValue, atIndex + _nextIndex);
    if (dotIndex <= atIndex + _nextIndex) {
      return false;
    }
    return dotIndex < normalized.length - _nextIndex;
  }

  String _detectCsvDelimiter(String content) {
    final lineBreakIndex = content.indexOf(_lineSplitExpression);
    final sample = lineBreakIndex < _startIndex
        ? content
        : content.substring(_startIndex, lineBreakIndex);
    final commaCount = _countOccurrences(sample, _csvDelimiter);
    final semicolonCount = _countOccurrences(sample, _csvAlternateDelimiter);
    return semicolonCount > commaCount ? _csvAlternateDelimiter : _csvDelimiter;
  }

  int _countOccurrences(String value, String pattern) {
    if (pattern.isEmpty) {
      return _startIndex;
    }
    var count = _startIndex;
    var start = _startIndex;
    while (true) {
      final index = value.indexOf(pattern, start);
      if (index < _startIndex) {
        break;
      }
      count += _nextIndex;
      start = index + _nextIndex;
    }
    return count;
  }

  List<EmailContactImportContact> _parseVcardContacts(String content) {
    final lines = _unfoldVcardLines(content);
    final contacts = <EmailContactImportContact>[];
    String? currentName;
    var currentEmails = <String>[];

    void flushCurrentCard() {
      if (currentEmails.isEmpty) {
        currentName = null;
        currentEmails = <String>[];
        return;
      }
      for (final String email in currentEmails) {
        contacts.add(
          EmailContactImportContact(address: email, displayName: currentName),
        );
        _enforceContactLimit(contacts.length);
      }
      currentName = null;
      currentEmails = <String>[];
    }

    for (final String line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final upper = trimmed.toUpperCase();
      if (upper.startsWith(_vcardBeginKey)) {
        currentName = null;
        currentEmails = <String>[];
        continue;
      }
      if (upper.startsWith(_vcardEndKey)) {
        flushCurrentCard();
        continue;
      }
      if (_isVcardField(upper, _vcardFullNameKey)) {
        final value = _vcardValue(trimmed);
        if (value != null && value.trim().isNotEmpty) {
          currentName = value.trim();
        }
        continue;
      }
      if (_isVcardField(upper, _vcardNameKey) &&
          (currentName == null || currentName!.trim().isEmpty)) {
        final value = _vcardValue(trimmed);
        final name = _displayNameFromVcardName(value);
        if (name != null && name.isNotEmpty) {
          currentName = name;
        }
        continue;
      }
      if (_isVcardAddressField(upper)) {
        final value = _vcardValue(trimmed);
        if (value == null || value.trim().isEmpty) {
          continue;
        }
        final emails = _splitVcardEmails(
          value,
          xmpp: const {
            _vcardJabberKey,
            _vcardXmppKey,
            _vcardJabberIdKey,
          }.contains(_vcardFieldName(upper)),
        );
        if (emails.isNotEmpty) {
          currentEmails.addAll(emails);
        }
      }
    }

    flushCurrentCard();
    return contacts;
  }

  List<String> _unfoldVcardLines(String content) {
    final rawLines = content.split(_lineSplitExpression);
    final unfolded = <String>[];
    final buffer = StringBuffer();
    var hasBuffer = false;
    for (final String line in rawLines) {
      if (_isVcardContinuationLine(line)) {
        buffer.write(line.trimLeft());
        hasBuffer = true;
        continue;
      }
      if (hasBuffer) {
        unfolded.add(buffer.toString());
        buffer.clear();
        hasBuffer = false;
      }
      if (line.isNotEmpty) {
        buffer.write(line);
        hasBuffer = true;
      }
    }
    if (hasBuffer) {
      unfolded.add(buffer.toString());
    }
    return unfolded;
  }

  bool _isVcardContinuationLine(String line) {
    return line.startsWith(_spaceValue) || line.startsWith(_tabValue);
  }

  bool _isVcardField(String upperLine, String key) {
    final field = _vcardFieldName(upperLine);
    return field == key;
  }

  bool _isVcardAddressField(String upperLine) {
    final field = _vcardFieldName(upperLine);
    return field == _vcardEmailKey ||
        field == _vcardImppKey ||
        field == _vcardJabberKey ||
        field == _vcardXmppKey ||
        field == _vcardJabberIdKey;
  }

  String? _vcardFieldName(String upperLine) {
    final delimiterIndex = _vcardDelimiterIndex(upperLine);
    if (delimiterIndex <= _startIndex) {
      return null;
    }
    final rawName = upperLine.substring(_startIndex, delimiterIndex);
    final groupIndex = rawName.lastIndexOf(_vcardGroupDelimiter);
    if (groupIndex < _startIndex) {
      return rawName;
    }
    return rawName.substring(groupIndex + _nextIndex);
  }

  int _vcardDelimiterIndex(String value) {
    final valueIndex = value.indexOf(_vcardValueDelimiter);
    final paramIndex = value.indexOf(_vcardNameSeparator);
    if (valueIndex < _startIndex) {
      return paramIndex;
    }
    if (paramIndex < _startIndex) {
      return valueIndex;
    }
    return valueIndex < paramIndex ? valueIndex : paramIndex;
  }

  String? _vcardValue(String line) {
    final index = line.indexOf(_vcardValueDelimiter);
    if (index < _startIndex) {
      return null;
    }
    return line.substring(index + _nextIndex);
  }

  String? _displayNameFromVcardName(String? value) {
    final normalized = value?.trim();
    if (normalized == null || normalized.isEmpty) {
      return null;
    }
    final parts = normalized.split(_vcardNameSeparator);
    final ordered = <String?>[
      _safePart(parts, _vcardPrefixIndex),
      _safePart(parts, _vcardFirstNameIndex),
      _safePart(parts, _vcardAdditionalNameIndex),
      _safePart(parts, _vcardLastNameIndex),
      _safePart(parts, _vcardSuffixIndex),
    ];
    return _joinNonEmpty(ordered);
  }

  String? _safePart(List<String> parts, int index) {
    if (index < _startIndex || index >= parts.length) {
      return null;
    }
    final value = parts[index].trim();
    return value.isEmpty ? null : value;
  }

  List<String> _splitVcardEmails(String value, {required bool xmpp}) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return const <String>[];
    }
    final Iterable<String> parts = trimmed.split(_vcardEmailSplitExpression);
    return parts
        .map((part) => _normalizeImportedContactAddress(part, xmpp: xmpp))
        .where((part) => part.isNotEmpty)
        .toList();
  }

  Future<EmailContactImportSummary> _importContacts(
    List<EmailContactImportContact> contacts,
    void Function(ExportStage, int?, int?)? onProgress,
  ) async {
    final seen = <String>{};
    var duplicates = _startIndex;
    var invalid = _startIndex;
    var failed = _startIndex;
    var imported = _startIndex;

    final toImport = <EmailContactImportContact>[];
    for (final EmailContactImportContact contact in contacts) {
      final normalized = _normalizeImportedContactAddress(contact.address);
      if (normalized.isEmpty || !normalized.isValidEmailAddress) {
        invalid += _nextIndex;
        continue;
      }
      if (!seen.add(normalized)) {
        duplicates += _nextIndex;
        continue;
      }
      toImport.add(
        EmailContactImportContact(
          address: normalized,
          displayName: contact.displayName,
        ),
      );
    }

    const batchSize = 25;
    onProgress?.call(ExportStage.writing, 0, toImport.length);
    for (var index = _startIndex; index < toImport.length; index += batchSize) {
      final rawEnd = index + batchSize;
      final end = rawEnd > toImport.length ? toImport.length : rawEnd;
      final batch = toImport.sublist(index, end);
      for (final contact in batch) {
        try {
          await _emailService.createContactAddress(
            address: contact.address,
            displayName: contact.displayName,
          );
          imported += _nextIndex;
        } on EmailServiceException {
          failed += _nextIndex;
        } on EmailProvisioningException {
          failed += _nextIndex;
        } on DeltaChatException {
          failed += _nextIndex;
        }
        onProgress?.call(
          ExportStage.writing,
          imported + failed,
          toImport.length,
        );
      }
    }

    if (imported > _startIndex) {
      onProgress?.call(ExportStage.reading, null, null);
      try {
        await _emailService.syncContactsFromCore();
      } on EmailServiceException {
        throw const EmailContactImportFailedException();
      } on EmailProvisioningException {
        throw const EmailContactImportFailedException();
      } on DeltaChatException {
        throw const EmailContactImportFailedException();
      }
    }

    if (imported == _startIndex && failed > _startIndex) {
      throw const EmailContactImportFailedException();
    }

    return EmailContactImportSummary(
      total: contacts.length,
      imported: imported,
      duplicates: duplicates,
      invalid: invalid,
      failed: failed,
    );
  }
}

class _CsvHeaderMap {
  const _CsvHeaderMap({
    required this.emailIndices,
    this.nameIndex,
    this.firstNameIndex,
    this.middleNameIndex,
    this.lastNameIndex,
    this.nicknameIndex,
  });

  final List<int> emailIndices;
  final int? nameIndex;
  final int? firstNameIndex;
  final int? middleNameIndex;
  final int? lastNameIndex;
  final int? nicknameIndex;

  factory _CsvHeaderMap.fromHeaders(List<String> headers) {
    final normalized = headers
        .map((header) => _canonicalHeaderKey(header))
        .toList();
    final emailIndices = <int>[];
    for (
      var index = _startIndex;
      index < normalized.length;
      index += _nextIndex
    ) {
      if (_isAddressHeader(normalized[index])) {
        emailIndices.add(index);
      }
    }
    return _CsvHeaderMap(
      emailIndices: emailIndices,
      nameIndex: _firstIndexForKeys(normalized, _fullNameHeaderKeys),
      firstNameIndex: _firstIndexForKeys(normalized, _firstNameHeaderKeys),
      middleNameIndex: _firstIndexForKeys(normalized, _middleNameHeaderKeys),
      lastNameIndex: _firstIndexForKeys(normalized, _lastNameHeaderKeys),
      nicknameIndex: _firstIndexForKeys(normalized, _nicknameHeaderKeys),
    );
  }

  String? displayNameFor(List<String> row) {
    final direct = _fieldAt(row, nameIndex);
    if (direct != null) {
      return direct;
    }
    final composed = _joinNonEmpty(<String?>[
      _fieldAt(row, firstNameIndex),
      _fieldAt(row, middleNameIndex),
      _fieldAt(row, lastNameIndex),
    ]);
    if (composed != null) {
      return composed;
    }
    return _fieldAt(row, nicknameIndex);
  }
}

class _CsvParser {
  const _CsvParser({required this.delimiter});

  final String delimiter;

  List<List<String>> parse(String content) {
    if (content.isEmpty) {
      return const <List<String>>[];
    }
    final rows = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    var inQuotes = false;
    var index = _startIndex;

    void flushField() {
      row.add(field.toString());
      field.clear();
    }

    void flushRow() {
      if (_rowHasValue(row)) {
        rows.add(row);
      }
      row = <String>[];
    }

    while (index < content.length) {
      final char = content[index];
      if (char == _csvQuote) {
        final next = index + _nextIndex;
        final hasNext = next < content.length;
        final escaped = hasNext && content[next] == _csvQuote;
        if (inQuotes && escaped) {
          field.write(_csvQuote);
          index = next;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (!inQuotes && char == delimiter) {
        flushField();
      } else if (!inQuotes && _isLineBreak(char)) {
        flushField();
        flushRow();
        final next = index + _nextIndex;
        if (char == _carriageReturn &&
            next < content.length &&
            content[next] == _lineFeed) {
          index = next;
        }
      } else {
        field.write(char);
      }
      index += _nextIndex;
    }

    if (field.length > _startIndex || row.isNotEmpty) {
      flushField();
      flushRow();
    }

    return rows;
  }

  bool _isLineBreak(String char) {
    return char == _lineFeed || char == _carriageReturn;
  }

  bool _rowHasValue(List<String> row) {
    for (final String value in row) {
      if (value.trim().isNotEmpty) {
        return true;
      }
    }
    return false;
  }
}

class _HeaderlessRowParseResult {
  const _HeaderlessRowParseResult({required this.emails, this.displayName});

  final List<String> emails;
  final String? displayName;
}

String _canonicalHeaderKey(String value) {
  final normalized = value.trim().toLowerCase();
  return normalized.replaceAll(_headerSanitizer, _emptyValue);
}

int? _firstIndexForKeys(List<String> headers, Set<String> keys) {
  for (var index = _startIndex; index < headers.length; index += _nextIndex) {
    if (keys.contains(headers[index])) {
      return index;
    }
  }
  return null;
}

bool _isAddressHeader(String header) {
  if (header.isEmpty) {
    return false;
  }
  if (header.contains(_emailHeaderTypeToken)) {
    return false;
  }
  return header.contains(_emailHeaderToken) ||
      header.contains(_xmppHeaderToken) ||
      header.contains(_imppHeaderToken) ||
      header.contains(_jidHeaderToken) ||
      header.contains(_jabberHeaderToken);
}

String? _joinNonEmpty(List<String?> parts) {
  final filtered = <String>[];
  for (final String? part in parts) {
    final value = part?.trim();
    if (value != null && value.isNotEmpty) {
      filtered.add(value);
    }
  }
  if (filtered.isEmpty) {
    return null;
  }
  return filtered.join(_spaceValue);
}

String? _fieldAt(List<String> row, int? index) {
  if (index == null || index < _startIndex || index >= row.length) {
    return null;
  }
  final value = row[index].trim();
  return value.isEmpty ? null : value;
}
