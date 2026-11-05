// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:uuid/uuid.dart';

import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/transport.dart';

enum ContactExportFormat { csv, vcard }

extension ContactExportFormatMetadata on ContactExportFormat {
  bool get isCsv => this == ContactExportFormat.csv;

  bool get isVcard => this == ContactExportFormat.vcard;

  String get fileExtension => switch (this) {
    ContactExportFormat.csv => 'csv',
    ContactExportFormat.vcard => 'vcf',
  };
}

class ContactExportEntry {
  const ContactExportEntry({
    required this.address,
    required this.transport,
    this.displayName,
  });

  final String address;
  final MessageTransport transport;
  final String? displayName;
}

class ContactExportLabels {
  const ContactExportLabels({
    required this.csvHeaderName,
    required this.csvHeaderAddress,
    required this.fallbackLabel,
  });

  final String csvHeaderName;
  final String csvHeaderAddress;
  final String fallbackLabel;
}

class ContactExporter {
  const ContactExporter._();

  static Future<File> exportContacts({
    required List<ContactExportEntry> contacts,
    required ContactExportFormat format,
    required String fileLabel,
    required ContactExportLabels labels,
    void Function(int completed, int total)? onProgress,
  }) async {
    onProgress?.call(0, contacts.length);
    final String exportBody = format.isCsv
        ? _buildCsv(contacts, labels, onProgress)
        : _buildVcard(contacts, onProgress);
    final String sanitizedLabel = _sanitizeLabel(
      fileLabel,
      labels.fallbackLabel,
    );
    return _writeExportFile(exportBody, sanitizedLabel, format.fileExtension);
  }
}

String _buildCsv(
  List<ContactExportEntry> contacts,
  ContactExportLabels labels,
  void Function(int, int)? onProgress,
) {
  final String csvHeaderLine =
      '${_escapeCsvField(labels.csvHeaderName)},${_escapeCsvField(labels.csvHeaderAddress)}';
  final StringBuffer buffer = StringBuffer()..writeln(csvHeaderLine);
  for (var index = 0; index < contacts.length; index++) {
    final contact = contacts[index];
    final String name = contact.displayName?.trim() ?? '';
    final String address = contact.address.trim();
    buffer
      ..write(_escapeCsvField(name))
      ..write(',')
      ..writeln(_escapeCsvField(address));
    onProgress?.call(index + 1, contacts.length);
  }
  return buffer.toString().trim();
}

String _buildVcard(
  List<ContactExportEntry> contacts,
  void Function(int, int)? onProgress,
) {
  final StringBuffer buffer = StringBuffer();
  for (var index = 0; index < contacts.length; index++) {
    final contact = contacts[index];
    final String address = contact.address.trim();
    final String name = (contact.displayName?.trim() ?? '').isNotEmpty
        ? contact.displayName!.trim()
        : address;
    final String escapedName = _escapeVcardValue(name);
    final String escapedAddress = _escapeVcardValue(address);
    final String addressLine = contact.transport.isXmpp
        ? 'IMPP:xmpp:$escapedAddress'
        : 'EMAIL:$escapedAddress';
    buffer
      ..writeln('BEGIN:VCARD')
      ..writeln('VERSION:3.0')
      ..writeln('FN:$escapedName')
      ..writeln(addressLine)
      ..writeln('END:VCARD')
      ..writeln();
    onProgress?.call(index + 1, contacts.length);
  }
  return buffer.toString().trim();
}

String _escapeCsvField(String value) {
  final bool needsQuotes =
      value.contains(',') || value.contains('"') || value.contains('\n');
  final String escaped = value.replaceAll('"', '""');
  if (!needsQuotes) {
    return escaped;
  }
  return '"$escaped"';
}

String _escapeVcardValue(String value) {
  return value
      .replaceAll('\\', '\\\\')
      .replaceAll('\r', '\\n')
      .replaceAll('\n', '\\n')
      .replaceAll(';', '\\;')
      .replaceAll(',', '\\,');
}

String _sanitizeLabel(String input, String fallbackLabel) {
  final String trimmed = input.trim().toLowerCase();
  final RegExp pattern = RegExp(r'[^a-z0-9_-]');
  final String sanitized = trimmed.replaceAll(pattern, '_');
  if (sanitized.isEmpty) {
    return fallbackLabel;
  }
  return sanitized;
}

Future<File> _writeExportFile(
  String text,
  String label,
  String extension,
) async {
  final Directory tempDir = await appOwnedTemporaryDirectory(
    contactExportTempDirectoryName,
  );
  if (!await tempDir.exists()) {
    await tempDir.create(recursive: true);
  }
  final String exportToken = const Uuid().v4();
  final String fileName = '$label-$exportToken.$extension';
  final File file = File('${tempDir.path}/$fileName');
  var encoded = false;
  try {
    await file.writeAsString(text, flush: true);
    encoded = true;
    return file;
  } finally {
    if (!encoded && await file.exists()) await file.delete();
  }
}
