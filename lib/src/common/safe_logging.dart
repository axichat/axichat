// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

class SafeLogging {
  static const refreshDiagnosticsEnabled = bool.fromEnvironment(
    'AXICHAT_REFRESH_DIAGNOSTICS',
  );

  static void traceRefresh(String message) {
    if (refreshDiagnosticsEnabled) {
      debugPrintSynchronously('AXI_REFRESH ${sanitizeMessage(message)}');
    }
  }

  static const historyDiagnosticsEnabled =
      kDebugMode && bool.fromEnvironment('AXICHAT_HISTORY_DIAGNOSTICS');

  static void traceHistory(String message) {
    if (historyDiagnosticsEnabled) {
      debugPrintSynchronously('AXI_HISTORY_TRACE ${sanitizeMessage(message)}');
    }
  }

  static const bool menuDiagnosticsEnabled = bool.fromEnvironment(
    'AXICHAT_MENU_DIAGNOSTICS',
  );
  static const String menuDiagnosticsLoggerName = 'AxiPopover';
  static const String _debugLogDefaultName = 'Axichat';
  static const String profileFrameTimingLoggerName = 'FrameTiming';
  static const String profileTraceLoggerName = 'ProfileTrace';
  static const String redactedAccount = '<account>';
  static const String redactedPath = '<path>';
  static const String redactedSecret = '<secret>';
  static const Set<String> _suppressedDebugLoggerNames = <String>{
    'AwaitableDataSender',
    'PingManager',
    'StreamManagementManager',
    'XmppStreamManagementManager',
  };
  static const Set<String> _suppressedDebugMessages = <String>{
    'Handling error message...',
    'Updating message error',
  };
  static const Set<String> _suppressedDebugMessagePrefixes = <String>{
    'Sending to main:',
    'Received main:',
  };

  static const int _minSecretLength = 32;
  static const int _minSecretPreviewLength = 8;
  static const int _secretPreviewPrefixLength = 4;

  static const int _maxInputLengthForFullSanitize = 1024;
  static const int _xmppTrafficScanLimit = 512;

  static const String _xmppTrafficOutPrefix = '==>';
  static const String _xmppTrafficInPrefix = '<==';
  static const String _xmppAvatarDataXmlns = 'urn:xmpp:avatar:data';
  static const String _xmppAvatarMetadataXmlns = 'urn:xmpp:avatar:metadata';
  static const String _xmppMamXmlnsPrefix = 'urn:xmpp:mam';
  static const String _calendarSyncTag = 'calendar_sync';

  static final RegExp _xmppTrafficFirstTagPattern = RegExp(
    r'<(iq|message|presence)(?=[\s/>])',
  );
  static final RegExp _xmppEmbeddedXmlPattern = RegExp(
    r'<(?:[\w.-]+:)?(?:auth|authenticate|initial-response|challenge|response|success|failure|token|password|message|presence|iq|body|subject|status|encrypted|slot|header)(?=[\s/>])',
    caseSensitive: false,
  );
  static final RegExp _xmppStreamManagementAckTrafficPattern = RegExp(
    r'''^(?:==>|<==)\s*<(?:a|r)\b[^>]*\bxmlns\s*=\s*['"]urn:xmpp:sm:\d+['"]''',
    caseSensitive: false,
  );
  static final RegExp _xmppStreamManagementCounterPattern = RegExp(
    r'\b(?:c2s|s2c)\b',
    caseSensitive: false,
  );
  static final RegExp _xmppInternalHandlerPattern = RegExp(
    r'^(Running handler for|Processing ended early for|Lock aquired for)\b',
  );
  static final RegExp _xmppTrafficTypeAttrPattern = RegExp(
    r'''\stype\s*=\s*['"](get|set|result|error|chat|groupchat|normal|headline|unavailable|subscribe|subscribed|unsubscribe|unsubscribed|probe)['"]''',
  );

  static final RegExp _jsonPasswordPattern = RegExp(
    r'("(?:(?:old_|new_)?password|password2|passphrase)"\s*:\s*")[^"]*"',
    caseSensitive: false,
  );
  static final RegExp _keyValuePasswordPattern = RegExp(
    r'(\b(?:(?:old_|new_)?password|password2|passphrase)\b\s*[:=]\s*)\S+',
    caseSensitive: false,
  );
  static final RegExp _authorizationHeaderPattern = RegExp(
    r'(\bAuthorization\b\s*:\s*)([^\r\n]+)',
    caseSensitive: false,
  );
  static final RegExp _xAuthTokenHeaderPattern = RegExp(
    r'(\bX-Auth-Token\b\s*:\s*)([^\r\n]+)',
    caseSensitive: false,
  );

  static final RegExp _fileUriPattern = RegExp(r'\bfile://\S+');
  static final RegExp _absolutePathTokenPattern = RegExp(
    r'''(^|[\s\(\[\{<'"=,:])(?:~/|/|[A-Za-z]:\\|\\\\)\S+''',
  );
  static final RegExp _pathTrailingPunctuationPattern = RegExp(
    r'''[)\]\},;.'"]+$''',
  );
  static final RegExp _accountIdentifierTokenPattern = RegExp(
    r'''[^\s"'=<>]+@[^\s"'=<>]+''',
  );
  static final RegExp _hexSecretPattern = RegExp(
    '\\b[a-fA-F0-9]{$_minSecretLength,}\\b',
  );
  static final RegExp _tokenSecretPattern = RegExp(
    '\\b[A-Za-z0-9_-]{$_minSecretLength,}\\b',
  );
  static final RegExp _base64SecretPattern = RegExp(
    '[A-Za-z0-9+/=]{$_minSecretLength,}',
  );

  static void debugLog(
    String message, {
    String? name,
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (!kDebugMode) {
      return;
    }
    developer.log(
      sanitizeMessage(message),
      name: name ?? _debugLogDefaultName,
      error: error == null ? null : sanitizeError(error),
      stackTrace: stackTrace == null
          ? null
          : StackTrace.fromString(sanitizeStackTrace(stackTrace)),
    );
  }

  static void profileTrace(
    String operation,
    String phase, {
    Map<String, Object?> fields = const <String, Object?>{},
  }) {}

  static String profileFingerprint(String value) {
    var hash = 0x811c9dc5;
    for (final codeUnit in value.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  static bool shouldEmitDebugRecord(LogRecord record) {
    if (record.level >= Level.WARNING) {
      return true;
    }

    if (_xmppStreamManagementAckTrafficPattern.hasMatch(record.message)) {
      return false;
    }

    if (record.message.startsWith(_xmppTrafficOutPrefix) ||
        record.message.startsWith(_xmppTrafficInPrefix)) {
      return true;
    }

    if (_loggerNameContainsAny(
          record.loggerName,
          _suppressedDebugLoggerNames,
        ) &&
        record.level < Level.INFO) {
      return false;
    }

    if (_xmppStreamManagementCounterPattern.hasMatch(record.message)) {
      return false;
    }

    if (_xmppInternalHandlerPattern.hasMatch(record.message)) {
      return false;
    }

    if (_suppressedDebugMessages.contains(record.message)) {
      return false;
    }

    for (final prefix in _suppressedDebugMessagePrefixes) {
      if (record.message.startsWith(prefix)) {
        return false;
      }
    }

    return !record.message.contains('completer for ');
  }

  static bool shouldEmitProfileRecord(LogRecord record) {
    if (menuDiagnosticsEnabled &&
        record.loggerName == menuDiagnosticsLoggerName) {
      return true;
    }
    if (record.error != null || record.stackTrace != null) {
      return true;
    }
    return record.level >= Level.SEVERE;
  }

  static String formatDebugRecord(LogRecord record) => formatRecord(record);

  static String formatProfileRecord(LogRecord record) {
    final formatted = formatRecord(record);
    return record.loggerName.isEmpty
        ? formatted
        : '${record.loggerName}: $formatted';
  }

  static String formatRecord(LogRecord record) {
    final sanitizedMessage = sanitizeMessage(record.message);
    final sanitizedError = sanitizeError(record.error);
    final sanitizedStackTrace = sanitizeStackTrace(record.stackTrace);
    final buffer = StringBuffer()
      ..write('${record.level.name}: ${record.time}: $sanitizedMessage');
    if (record.error != null) {
      buffer.write(' Exception: $sanitizedError');
    }
    if (record.stackTrace != null) {
      buffer.write(' Stack Trace: $sanitizedStackTrace');
    }
    return buffer.toString();
  }

  static String sanitizeMessage(String message) => _sanitize(message);

  static bool _loggerNameContainsAny(String loggerName, Set<String> names) {
    for (final name in names) {
      if (loggerName.contains(name)) {
        return true;
      }
    }
    return false;
  }

  static String sanitizeError(Object? error) =>
      error == null ? '' : _sanitize(error.toString());

  static String sanitizeStackTrace(StackTrace? stackTrace) => stackTrace == null
      ? ''
      : _sanitize(stackTrace.toString(), isStackTrace: true);

  static String _sanitize(String input, {bool isStackTrace = false}) {
    if (input.startsWith(_xmppTrafficOutPrefix) ||
        input.startsWith(_xmppTrafficInPrefix)) {
      return _summarizeXmppTraffic(input);
    }

    if (!isStackTrace && input.length > _maxInputLengthForFullSanitize) {
      return '$redactedSecret (log omitted, ${input.length} chars)';
    }

    return _sanitizeContent(input);
  }

  static String _sanitizeContent(String input) {
    if (input.startsWith('Unhandled nonza received:') ||
        _xmppEmbeddedXmlPattern.hasMatch(input)) {
      return redactedSecret;
    }
    var output = input;
    output = output.replaceAllMapped(
      _jsonPasswordPattern,
      (m) => '${m.group(1)}$redactedSecret"',
    );
    output = output.replaceAllMapped(
      _keyValuePasswordPattern,
      (m) => '${m.group(1)}$redactedSecret',
    );
    output = output.replaceAllMapped(
      _authorizationHeaderPattern,
      (m) => '${m.group(1)}$redactedSecret',
    );
    output = output.replaceAllMapped(
      _xAuthTokenHeaderPattern,
      (m) => '${m.group(1)}$redactedSecret',
    );
    output = output.replaceAll(_fileUriPattern, redactedPath);
    output = output.replaceAllMapped(_absolutePathTokenPattern, (m) {
      final matchText = m.group(0) ?? '';
      final leading = m.group(1) ?? '';
      final pathWithSuffix = matchText.substring(leading.length);
      final suffixMatch = _pathTrailingPunctuationPattern.firstMatch(
        pathWithSuffix,
      );
      final suffix = suffixMatch?.group(0) ?? '';
      return '$leading$redactedPath$suffix';
    });
    output = output.replaceAllMapped(
      _accountIdentifierTokenPattern,
      (_) => redactedAccount,
    );
    output = output.replaceAllMapped(_base64SecretPattern, _redactBase64Match);
    output = output.replaceAllMapped(_hexSecretPattern, _redactSecretMatch);
    output = output.replaceAllMapped(_tokenSecretPattern, _redactSecretMatch);
    return output;
  }

  static String _summarizeXmppTraffic(String input) {
    final totalLength = input.length;
    final direction = input.startsWith(_xmppTrafficInPrefix)
        ? _xmppTrafficInPrefix
        : _xmppTrafficOutPrefix;

    final scannedPrefix = input.substring(
      direction.length,
      totalLength.clamp(direction.length, _xmppTrafficScanLimit),
    );
    final start = scannedPrefix.indexOf('<');
    final stanza = start < 0
        ? null
        : _xmppTrafficFirstTagPattern.matchAsPrefix(scannedPrefix, start);
    if (stanza == null) {
      return '$direction $redactedSecret';
    }
    final end = scannedPrefix.indexOf('>', stanza.end);
    final type = end < 0
        ? null
        : _xmppTrafficTypeAttrPattern
              .firstMatch(scannedPrefix.substring(stanza.end, end))
              ?.group(1);
    final flags = <String>[
      if (scannedPrefix.contains(_xmppAvatarDataXmlns)) _xmppAvatarDataXmlns,
      if (scannedPrefix.contains(_xmppAvatarMetadataXmlns))
        _xmppAvatarMetadataXmlns,
      if (scannedPrefix.contains(_xmppMamXmlnsPrefix)) _xmppMamXmlnsPrefix,
      if (scannedPrefix.contains(_calendarSyncTag)) _calendarSyncTag,
    ];
    final renderedType = type == null ? '' : ' type=$type';
    final renderedFlags = flags.isEmpty ? '' : ' flags=${flags.join(',')}';
    return '$direction ($totalLength chars) <${stanza.group(1)}>'
        '$renderedType$renderedFlags';
  }

  static String _redactSecretMatch(Match match) {
    final value = match.group(0);
    if (value == null || value.isEmpty) return redactedSecret;
    if (value.length <= _minSecretPreviewLength) return redactedSecret;
    final prefix = value.substring(0, _secretPreviewPrefixLength);
    return '$redactedSecret($prefix…len=${value.length})';
  }

  static String _redactBase64Match(Match match) {
    final value = match.group(0);
    if (value == null || value.isEmpty) return redactedSecret;
    return '$redactedSecret(len=${value.length})';
  }
}

extension SafeLogger on Logger {
  void safeFine(String message, [Object? error, StackTrace? stackTrace]) {
    _safeLog(Level.FINE, message, error, stackTrace);
  }

  void safeWarning(String message, [Object? error, StackTrace? stackTrace]) {
    _safeLog(Level.WARNING, message, error, stackTrace);
  }

  void _safeLog(
    Level level,
    String message,
    Object? error,
    StackTrace? stackTrace,
  ) {
    final safeMessage = SafeLogging.sanitizeMessage(message);
    final safeError = SafeLogging.sanitizeError(error);
    final safeStackTrace = stackTrace == null
        ? null
        : StackTrace.fromString(SafeLogging.sanitizeStackTrace(stackTrace));
    log(
      level,
      safeMessage,
      safeError.isEmpty ? null : safeError,
      safeStackTrace,
    );
  }
}
