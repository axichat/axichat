// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:isolate';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/email/models/email_attachment.dart';
import 'package:axichat/src/email/models/email_submission_result.dart';
import 'package:axichat/src/email/service/delta_chat_exception.dart'
    show EmailDeltaWorkerRuntimeException;
import 'package:axichat/src/email/service/email_service_exception.dart'
    show EmailServiceExternalSendingUnavailableException;
import 'package:axichat/src/email/transport/email_delta_transport.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:delta_ffi/delta_safe.dart';
import 'package:flutter/foundation.dart';
import 'package:json_rpc_2/error_code.dart' as json_rpc_error;
import 'package:json_rpc_2/json_rpc_2.dart' as json_rpc;
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:stream_channel/isolate_channel.dart';

export 'package:axichat/src/email/service/delta_chat_exception.dart'
    show EmailDeltaWorkerRuntimeException;

enum _RuntimeOwnerReleaseResult { released, missing, refused }

Future<File> _deltaDatabaseFileFor(String databasePrefix) {
  return dbFileFor('${databasePrefix}_email');
}

const String _emailDeltaRpcMethodPrefix = 'axichat.email.';
const String _emailDeltaRpcEventMethod = 'axichat.email.event';
const String _emailDeltaRpcShutdownProgressMethod =
    'axichat.email.shutdownProgress';
const String _emailDeltaRpcStorageRelocationMethod =
    'axichat.email.storageRelocation';
const String _emailDeltaRpcAuthorizeSubmissionMethod =
    'axichat.email.authorizeSubmission';
const String _emailDeltaRpcTypeKey = r'$type';
const String _emailDeltaRuntimeOwnerPrefix = 'axichat.emailDeltaRuntimeOwner.';
const String _emailDeltaWorkerOwnerPrefix = 'axichat.emailDeltaWorkerOwner.';
const Duration _emailDeltaRuntimeOwnerTimeout = Duration(seconds: 10);
const Duration _emailDeltaWorkerDisposeTimeout = Duration(seconds: 5);
String _emailDeltaRpcMethod(String op) => '$_emailDeltaRpcMethodPrefix$op';

bool _allowsLogoutRequest(String op) => switch (op) {
  'stopEventDeliveryForLogout' ||
  'cancelConfiguration' ||
  'waitForConfigurationCompletion' ||
  'runtimeState' ||
  'stop' ||
  'dispose' => true,
  _ => false,
};

String _emailDeltaRuntimeOwnerName(String databasePrefix) {
  return '$_emailDeltaRuntimeOwnerPrefix${normalizeAppOwnedPathSegment(databasePrefix)}';
}

String _emailDeltaWorkerOwnerName(String databasePrefix) {
  return '$_emailDeltaWorkerOwnerPrefix${normalizeAppOwnedPathSegment(databasePrefix)}';
}

@visibleForTesting
String debugEmailDeltaRuntimeOwnerNameForTesting(String databasePrefix) =>
    _emailDeltaRuntimeOwnerName(databasePrefix);

@visibleForTesting
String debugEmailDeltaWorkerOwnerNameForTesting(String databasePrefix) =>
    _emailDeltaWorkerOwnerName(databasePrefix);

Map<String, Object?> _emailDeltaWorkerConfigMessage({
  required SendPort mainPort,
  required String deltaDatabasePath,
  required String databasePrefix,
  required String databasePassphrase,
  required Map<String, bool> emailEncryptionBetaEnabledByAddress,
  required String? xmppSelfJid,
}) => {
  'mainPort': mainPort,
  'deltaDatabasePath': deltaDatabasePath,
  'databasePrefix': databasePrefix,
  'workerOwnerName': _emailDeltaWorkerOwnerName(databasePrefix),
  'databasePassphrase': databasePassphrase,
  'emailEncryptionBetaEnabledByAddress': Map<String, bool>.from(
    emailEncryptionBetaEnabledByAddress,
  ),
  'xmppSelfJid': xmppSelfJid,
};

Map<String, Object?> _emailDeltaRpcErrorPayload(Object error) {
  final payload = <String, Object?>{'type': _emailDeltaRpcErrorType(error)};
  if (error is DeltaAccountUnavailableException) {
    payload['accountId'] = error.accountId;
  }
  if (error is EmailDeltaStorageRelocationException) {
    payload['relocationFailure'] = error.name;
  }
  return payload;
}

String _emailDeltaRpcErrorType(Object error) {
  if (error is DeltaConfigurationTimeoutException) {
    return 'DeltaConfigurationTimeoutException';
  }
  if (error is DeltaAllocationException) {
    return 'DeltaAllocationException';
  }
  if (error is DeltaOperationException) {
    return 'DeltaOperationException';
  }
  if (error is DeltaStateException) {
    return 'DeltaStateException';
  }
  if (error is DeltaAccountUnavailableException) {
    return 'DeltaAccountUnavailableException';
  }
  if (error is DeltaTransportSecurityException) {
    return 'DeltaTransportSecurityException';
  }
  if (error is EmailDeltaImexTimeoutException) {
    return 'EmailDeltaImexTimeoutException';
  }
  if (error is EmailDeltaImexCancelledException) {
    return 'EmailDeltaImexCancelledException';
  }
  if (error is EmailDeltaStorageRelocationCancelledException) {
    return 'EmailDeltaStorageRelocationCancelledException';
  }
  if (error is EmailDeltaStorageRelocationException) {
    return 'EmailDeltaStorageRelocationException';
  }
  if (error is EmailDeltaImexException) {
    return 'EmailDeltaImexException';
  }
  if (error is EmailDeltaWorkerRuntimeException) {
    return 'EmailDeltaWorkerRuntimeException';
  }
  if (error is StateError) {
    return 'StateError';
  }
  return error.runtimeType.toString();
}

String _emailDeltaRpcErrorMessage(Object error) {
  if (error is EmailDeltaWorkerRuntimeException) {
    return error.message;
  }
  if (error is DeltaSafeException) {
    return error.message;
  }
  if (error is EmailDeltaImexException) {
    return error.message;
  }
  if (error is StateError) {
    return error.message;
  }
  return 'Delta worker request failed with ${error.runtimeType}.';
}

Object _emailDeltaRpcExceptionFromRpcError(json_rpc.RpcException exception) {
  final message = exception.message.isNotEmpty
      ? exception.message
      : 'Delta worker request failed.';
  final data = exception.data;
  final details = data is Map ? data : const <Object?, Object?>{};
  return switch (details['type']) {
    'DeltaConfigurationTimeoutException' =>
      const DeltaConfigurationTimeoutException(),
    'DeltaAllocationException' => DeltaAllocationException(message),
    'DeltaOperationException' => DeltaOperationException(message),
    'DeltaStateException' => DeltaStateException(message),
    'DeltaAccountUnavailableException' => switch (details['accountId']) {
      final int accountId => DeltaAccountUnavailableException(accountId),
      _ => DeltaOperationException(message),
    },
    'DeltaTransportSecurityException' => DeltaTransportSecurityException(
      message,
    ),
    'EmailDeltaImexTimeoutException' => const EmailDeltaImexTimeoutException(),
    'EmailDeltaImexCancelledException' =>
      const EmailDeltaImexCancelledException(),
    'EmailDeltaStorageRelocationCancelledException' =>
      const EmailDeltaStorageRelocationCancelledException(),
    'EmailDeltaStorageRelocationException' =>
      switch (details['relocationFailure']) {
        'invalidManifest' =>
          EmailDeltaStorageRelocationException.invalidManifest,
        'unsupportedVersion' =>
          EmailDeltaStorageRelocationException.unsupportedVersion,
        'wrongDatabase' => EmailDeltaStorageRelocationException.wrongDatabase,
        _ => const EmailDeltaWorkerRuntimeException(
          'Invalid storage relocation failure.',
        ),
      },
    'EmailDeltaImexException' => EmailDeltaImexException(message),
    'EmailDeltaWorkerRuntimeException' => EmailDeltaWorkerRuntimeException(
      message,
    ),
    'EmailServiceExternalSendingUnavailableException' =>
      const EmailServiceExternalSendingUnavailableException(),
    'StateError' => StateError(message),
    _ => EmailDeltaWorkerRuntimeException(message),
  };
}

Map<String, Object?> _decodedRpcParams(json_rpc.Parameters params) {
  final decoded = _decodeEmailDeltaRpcValue(params.value);
  if (decoded is Map<String, Object?>) {
    return decoded;
  }
  return const <String, Object?>{};
}

String? _opFromRpcMethod(String method) {
  if (!method.startsWith(_emailDeltaRpcMethodPrefix)) {
    return null;
  }
  return method.substring(_emailDeltaRpcMethodPrefix.length);
}

Object? _encodeEmailDeltaRpcValue(Object? value) {
  if (value == null || value is bool || value is num || value is String) {
    return value;
  }
  if (value is EmailSubmissionResult) {
    return switch (value) {
      EmailSubmissionAccepted(
        :final messageId,
        :final localPersistenceFailed,
      ) =>
        {
          _emailDeltaRpcTypeKey: 'EmailSubmissionAccepted',
          'messageId': messageId,
          'localPersistenceFailed': localPersistenceFailed,
        },
      EmailSubmissionNotSubmitted(:final error) => {
        _emailDeltaRpcTypeKey: 'EmailSubmissionNotSubmitted',
        'error': _emailDeltaRpcErrorMessage(error),
        if (error is EmailServiceExternalSendingUnavailableException)
          'accessDenied': true,
      },
      EmailSubmissionUnknown(:final error) => {
        _emailDeltaRpcTypeKey: 'EmailSubmissionUnknown',
        'error': _emailDeltaRpcErrorMessage(error),
      },
    };
  }
  if (value is Duration) {
    return {
      _emailDeltaRpcTypeKey: 'Duration',
      'microseconds': value.inMicroseconds,
    };
  }
  if (value is DateTime) {
    return {
      _emailDeltaRpcTypeKey: 'DateTime',
      'microsecondsSinceEpoch': value.microsecondsSinceEpoch,
      'isUtc': value.isUtc,
    };
  }
  if (value is MessageTimelineFilter) {
    return {_emailDeltaRpcTypeKey: 'MessageTimelineFilter', 'name': value.name};
  }
  if (value is DeltaOpenPgpKeyKind) {
    return {_emailDeltaRpcTypeKey: 'DeltaOpenPgpKeyKind', 'name': value.name};
  }
  if (value is EmailAttachment) {
    return {
      _emailDeltaRpcTypeKey: 'EmailAttachment',
      'path': value.path,
      'fileName': value.fileName,
      'sizeBytes': value.sizeBytes,
      'mimeType': value.mimeType,
      'width': value.width,
      'height': value.height,
      'caption': value.caption,
      'metadataId': value.metadataId,
    };
  }
  if (value is DeltaCoreEvent) {
    return {
      _emailDeltaRpcTypeKey: 'DeltaCoreEvent',
      'type': value.type,
      'data1': value.data1,
      'data2': value.data2,
      'data1Text': value.data1Text,
      'data2Text': value.data2Text,
      'accountId': value.accountId,
    };
  }
  if (value is DeltaOpenPgpKeyMetadata) {
    return {
      _emailDeltaRpcTypeKey: 'DeltaOpenPgpKeyMetadata',
      'kind': value.kind.name,
      'fingerprint': value.fingerprint,
      'userIds': _encodeEmailDeltaRpcValue(value.userIds),
      'hasExpectedAddress': value.hasExpectedAddress,
      'hasEncryptionCapability': value.hasEncryptionCapability,
      'isProtected': value.isProtected,
    };
  }
  if (value is DeltaContactPublicKeyImport) {
    return {
      _emailDeltaRpcTypeKey: 'DeltaContactPublicKeyImport',
      'metadata': _encodeEmailDeltaRpcValue(value.metadata),
      'contactId': value.contactId,
      'chatId': value.chatId,
    };
  }
  if (value is DeltaContactPublicKeyRemoval) {
    return {
      _emailDeltaRpcTypeKey: 'DeltaContactPublicKeyRemoval',
      'contactId': value.contactId,
      'chatId': value.chatId,
      'fallbackContactId': value.fallbackContactId,
      'fingerprint': value.fingerprint,
    };
  }
  if (value is EmailDeltaImexResult) {
    return {
      _emailDeltaRpcTypeKey: 'EmailDeltaImexResult',
      'accountId': value.accountId,
      'exportedPaths': _encodeEmailDeltaRpcValue(value.exportedPaths),
    };
  }
  if (value is DeltaChatSendCapabilities) {
    return {
      _emailDeltaRpcTypeKey: 'DeltaChatSendCapabilities',
      'exists': value.exists,
      'canSend': value.canSend,
      'isEncrypted': value.isEncrypted,
    };
  }
  if (value is DeltaChatlistEntry) {
    return {
      _emailDeltaRpcTypeKey: 'DeltaChatlistEntry',
      'chatId': value.chatId,
      'msgId': value.msgId,
    };
  }
  if (value is DeltaFreshMessageCount) {
    return {
      _emailDeltaRpcTypeKey: 'DeltaFreshMessageCount',
      'count': value.count,
      'supported': value.supported,
    };
  }
  if (value is DeltaChat) {
    return {
      _emailDeltaRpcTypeKey: 'DeltaChat',
      'id': value.id,
      'name': value.name,
      'contactAddress': value.contactAddress,
      'contactId': value.contactId,
      'contactName': value.contactName,
      'type': value.type,
    };
  }
  if (value is DeltaContact) {
    return {
      _emailDeltaRpcTypeKey: 'DeltaContact',
      'id': value.id,
      'address': value.address,
      'name': value.name,
    };
  }
  if (value is DeltaOriginalRecipients) {
    return {
      _emailDeltaRpcTypeKey: 'DeltaOriginalRecipients',
      'authors': value.authors,
      'fromName': value.fromName,
      'to': value.to,
      'cc': value.cc,
    };
  }
  if (value is DeltaMessage) {
    return {
      _emailDeltaRpcTypeKey: 'DeltaMessage',
      'id': value.id,
      'chatId': value.chatId,
      'text': value.text,
      'html': value.html,
      'subject': value.subject,
      'viewType': value.viewType,
      'infoType': value.infoType,
      'state': value.state,
      'filePath': value.filePath,
      'fileName': value.fileName,
      'fileMime': value.fileMime,
      'fileSize': value.fileSize,
      'width': value.width,
      'height': value.height,
      'timestamp': _encodeEmailDeltaRpcValue(value.timestamp),
      'isOutgoing': value.isOutgoing,
      'downloadState': value.downloadState,
      'error': value.error,
      'showPadlock': value.showPadlock,
      'senderAddress': value.senderAddress,
    };
  }
  if (value is DeltaMessageStatus) {
    return {
      _emailDeltaRpcTypeKey: 'DeltaMessageStatus',
      'id': value.id,
      'chatId': value.chatId,
      'state': value.state,
      'timestamp': _encodeEmailDeltaRpcValue(value.timestamp),
      'isOutgoing': value.isOutgoing,
      'error': value.error,
      'showPadlock': value.showPadlock,
    };
  }
  if (value is DeltaMessageRfc822Body) {
    return {
      _emailDeltaRpcTypeKey: 'DeltaMessageRfc822Body',
      'plainText': value.plainText,
      'htmlBody': value.htmlBody,
      'attachmentQuote': value.attachmentQuote,
      'isMixedBody': value.isMixedBody,
      if (value.plainSections.isNotEmpty)
        'plainSections': value.encodedPlainSections,
    };
  }
  if (value is DeltaQuotedMessage) {
    return {
      _emailDeltaRpcTypeKey: 'DeltaQuotedMessage',
      'id': value.id,
      'text': value.text,
    };
  }
  if (value is Map) {
    final result = <String, Object?>{};
    for (final entry in value.entries) {
      result[entry.key.toString()] = _encodeEmailDeltaRpcValue(entry.value);
    }
    return result;
  }
  if (value is Iterable) {
    return value.map(_encodeEmailDeltaRpcValue).toList(growable: false);
  }
  throw EmailDeltaWorkerRuntimeException(
    'Delta RPC value ${value.runtimeType} is not sendable.',
  );
}

Object? _decodeEmailDeltaRpcValue(Object? value) {
  if (value == null || value is bool || value is num || value is String) {
    return value;
  }
  if (value is List) {
    final decoded = value
        .map(_decodeEmailDeltaRpcValue)
        .toList(growable: false);
    if (decoded.every((item) => item is int)) {
      return decoded.cast<int>().toList(growable: false);
    }
    if (decoded.every((item) => item is String)) {
      return decoded.cast<String>().toList(growable: false);
    }
    return decoded;
  }
  if (value is! Map) {
    return value;
  }
  final map = <String, Object?>{};
  for (final entry in value.entries) {
    map[entry.key.toString()] = _decodeEmailDeltaRpcValue(entry.value);
  }
  final type = map[_emailDeltaRpcTypeKey];
  if (type is! String) {
    return map;
  }
  return switch (type) {
    'EmailSubmissionAccepted' => EmailSubmissionAccepted(
      messageId: _intValue(map['messageId']),
      localPersistenceFailed: map['localPersistenceFailed'] == true,
    ),
    'EmailSubmissionNotSubmitted' => EmailSubmissionNotSubmitted(
      map['accessDenied'] == true
          ? const EmailServiceExternalSendingUnavailableException()
          : EmailDeltaWorkerRuntimeException(_stringValue(map['error'])),
    ),
    'EmailSubmissionUnknown' => EmailSubmissionUnknown(
      EmailDeltaWorkerRuntimeException(_stringValue(map['error'])),
    ),
    'Duration' => Duration(microseconds: _intValue(map['microseconds'])),
    'DateTime' => DateTime.fromMicrosecondsSinceEpoch(
      _intValue(map['microsecondsSinceEpoch']),
      isUtc: map['isUtc'] == true,
    ),
    'MessageTimelineFilter' => MessageTimelineFilter.values.byName(
      _stringValue(map['name']),
    ),
    'DeltaOpenPgpKeyKind' => DeltaOpenPgpKeyKind.values.byName(
      _stringValue(map['name']),
    ),
    'EmailAttachment' => EmailAttachment(
      path: _stringValue(map['path']),
      fileName: _stringValue(map['fileName']),
      sizeBytes: _intValue(map['sizeBytes']),
      mimeType: _nullableStringValue(map['mimeType']),
      width: _nullableIntValue(map['width']),
      height: _nullableIntValue(map['height']),
      caption: _nullableStringValue(map['caption']),
      metadataId: _nullableStringValue(map['metadataId']),
    ),
    'DeltaCoreEvent' => DeltaCoreEvent(
      type: _intValue(map['type']),
      data1: _intValue(map['data1']),
      data2: _intValue(map['data2']),
      data1Text: _nullableStringValue(map['data1Text']),
      data2Text: _nullableStringValue(map['data2Text']),
      accountId: _nullableIntValue(map['accountId']),
    ),
    'DeltaOpenPgpKeyMetadata' => DeltaOpenPgpKeyMetadata(
      kind: DeltaOpenPgpKeyKind.values.byName(_stringValue(map['kind'])),
      fingerprint: _stringValue(map['fingerprint']),
      userIds: _stringListValue(map['userIds']),
      hasExpectedAddress: map['hasExpectedAddress'] == true,
      hasEncryptionCapability: map['hasEncryptionCapability'] == true,
      isProtected: map['isProtected'] == true,
    ),
    'DeltaContactPublicKeyImport' => DeltaContactPublicKeyImport(
      metadata: map['metadata'] as DeltaOpenPgpKeyMetadata,
      contactId: _intValue(map['contactId']),
      chatId: _intValue(map['chatId']),
    ),
    'DeltaContactPublicKeyRemoval' => DeltaContactPublicKeyRemoval(
      contactId: _intValue(map['contactId']),
      chatId: _intValue(map['chatId']),
      fallbackContactId: _intValue(map['fallbackContactId']),
      fingerprint: _stringValue(map['fingerprint']),
    ),
    'EmailDeltaImexResult' => EmailDeltaImexResult(
      accountId: _intValue(map['accountId']),
      exportedPaths: _stringListValue(map['exportedPaths']),
    ),
    'DeltaChatSendCapabilities' => DeltaChatSendCapabilities(
      exists: map['exists'] == true,
      canSend: _nullableBoolValue(map['canSend']),
      isEncrypted: _nullableBoolValue(map['isEncrypted']),
    ),
    'DeltaChatlistEntry' => DeltaChatlistEntry(
      chatId: _intValue(map['chatId']),
      msgId: _intValue(map['msgId']),
    ),
    'DeltaFreshMessageCount' => DeltaFreshMessageCount(
      count: _intValue(map['count']),
      supported: map['supported'] == true,
    ),
    'DeltaChat' => DeltaChat(
      id: _intValue(map['id']),
      name: _nullableStringValue(map['name']),
      contactAddress: _nullableStringValue(map['contactAddress']),
      contactId: _nullableIntValue(map['contactId']),
      contactName: _nullableStringValue(map['contactName']),
      type: _nullableIntValue(map['type']),
    ),
    'DeltaContact' => DeltaContact(
      id: _intValue(map['id']),
      address: _nullableStringValue(map['address']),
      name: _nullableStringValue(map['name']),
    ),
    'DeltaOriginalRecipients' => DeltaOriginalRecipients.withAuthors(
      authors: _stringListValue(map['authors']),
      fromName: _nullableStringValue(map['fromName']),
      to: _stringListValue(map['to']),
      cc: _stringListValue(map['cc']),
    ),
    'DeltaMessage' => DeltaMessage(
      id: _intValue(map['id']),
      chatId: _intValue(map['chatId']),
      text: _nullableStringValue(map['text']),
      html: _nullableStringValue(map['html']),
      subject: _nullableStringValue(map['subject']),
      viewType: _nullableIntValue(map['viewType']),
      infoType: _nullableIntValue(map['infoType']),
      state: _nullableIntValue(map['state']),
      filePath: _nullableStringValue(map['filePath']),
      fileName: _nullableStringValue(map['fileName']),
      fileMime: _nullableStringValue(map['fileMime']),
      fileSize: _nullableIntValue(map['fileSize']),
      width: _nullableIntValue(map['width']),
      height: _nullableIntValue(map['height']),
      timestamp: map['timestamp'] as DateTime?,
      isOutgoing: map['isOutgoing'] == true,
      downloadState: _nullableIntValue(map['downloadState']),
      error: _nullableStringValue(map['error']),
      showPadlock: map['showPadlock'] == true,
      senderAddress: _nullableStringValue(map['senderAddress']),
    ),
    'DeltaMessageStatus' => DeltaMessageStatus(
      id: _intValue(map['id']),
      chatId: _intValue(map['chatId']),
      state: _nullableIntValue(map['state']),
      timestamp: map['timestamp'] as DateTime?,
      isOutgoing: map['isOutgoing'] == true,
      error: _nullableStringValue(map['error']),
      showPadlock: map['showPadlock'] == true,
    ),
    'DeltaMessageRfc822Body' => DeltaMessageRfc822Body.fromJson({
      ...map,
      'ok': true,
    }),
    'DeltaQuotedMessage' => DeltaQuotedMessage(
      id: _nullableIntValue(map['id']),
      text: _nullableStringValue(map['text']),
    ),
    _ => map,
  };
}

@visibleForTesting
Object? encodeEmailDeltaRpcValueForTesting(Object? value) =>
    _encodeEmailDeltaRpcValue(value);

@visibleForTesting
Object? decodeEmailDeltaRpcValueForTesting(Object? value) =>
    _decodeEmailDeltaRpcValue(value);

int _intValue(Object? value) {
  if (value is int) return value;
  throw EmailDeltaWorkerRuntimeException('Expected int Delta RPC value.');
}

int? _nullableIntValue(Object? value) =>
    value == null ? null : _intValue(value);

String _stringValue(Object? value) {
  if (value is String) return value;
  throw EmailDeltaWorkerRuntimeException('Expected String Delta RPC value.');
}

String? _nullableStringValue(Object? value) =>
    value == null ? null : _stringValue(value);

bool? _nullableBoolValue(Object? value) {
  if (value == null) return null;
  if (value is bool) return value;
  throw EmailDeltaWorkerRuntimeException('Expected bool Delta RPC value.');
}

List<String> _stringListValue(Object? value) {
  if (value is List<String>) return value;
  if (value is List) {
    return value.map(_stringValue).toList(growable: false);
  }
  return const <String>[];
}

List<int> _intListValue(Object? value) {
  if (value is List<int>) return value;
  if (value is List) {
    return value.map(_intValue).toList(growable: false);
  }
  return const <int>[];
}

Map<String, Object?> _mapValue(Object? value) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) {
    return value.map((key, mapValue) => MapEntry(key.toString(), mapValue));
  }
  return const <String, Object?>{};
}

Map<String, bool> _boolMapValue(Object? value) {
  if (value is! Map) {
    return const <String, bool>{};
  }
  final result = <String, bool>{};
  for (final entry in value.entries) {
    final key = entry.key;
    final mapValue = entry.value;
    if (key is String && mapValue is bool) {
      result[key] = mapValue;
    }
  }
  return result;
}

class EmailDeltaWorkerRuntime implements EmailDeltaRuntime {
  final _submissionAuthorizers = <int, Future<bool> Function(int accountId)>{};
  int _nextSubmissionAuthorizationId = 0;

  EmailDeltaWorkerRuntime({
    String? Function()? xmppSelfJidProvider,
    Logger? logger,
    @visibleForTesting Duration? debugRequestTimeout,
    @visibleForTesting Duration? debugRuntimeOwnerTimeout,
    @visibleForTesting
    Future<SendPort> Function({
      required SendPort mainPort,
      required SendPort exitPort,
      required String deltaDatabasePath,
      required String databasePrefix,
      required String databasePassphrase,
      required Map<String, bool> emailEncryptionBetaEnabledByAddress,
      required String? xmppSelfJid,
    })?
    debugWorkerStarter,
  }) : _xmppSelfJidProvider = xmppSelfJidProvider,
       _requestTimeout = debugRequestTimeout ?? _defaultRequestTimeout,
       _storageInitializationTimeout =
           debugRequestTimeout ?? const Duration(minutes: 30),
       _runtimeOwnerTimeout =
           debugRuntimeOwnerTimeout ?? _emailDeltaRuntimeOwnerTimeout,
       _debugWorkerStarter = debugWorkerStarter,
       _log = logger ?? Logger('EmailDeltaWorkerRuntime');

  static const Duration _defaultRequestTimeout = Duration(minutes: 3);
  static const Duration _backgroundFetchRpcGracePeriod = Duration(seconds: 5);

  final String? Function()? _xmppSelfJidProvider;
  final Duration _requestTimeout;
  final Duration _storageInitializationTimeout;
  final Duration _runtimeOwnerTimeout;
  final Future<SendPort> Function({
    required SendPort mainPort,
    required SendPort exitPort,
    required String deltaDatabasePath,
    required String databasePrefix,
    required String databasePassphrase,
    required Map<String, bool> emailEncryptionBetaEnabledByAddress,
    required String? xmppSelfJid,
  })?
  _debugWorkerStarter;
  final Logger _log;
  StreamController<DeltaCoreEvent> _events =
      StreamController<DeltaCoreEvent>.broadcast(sync: true);
  final List<void Function(DeltaCoreEvent event)> _eventListeners = [];
  Map<String, bool> _emailEncryptionBetaEnabledByAddress =
      const <String, bool>{};
  Future<void>? _startFuture;
  Future<void>? _workerInitializationFuture;
  ReceivePort? _receivePort;
  ReceivePort? _exitPort;
  ReceivePort? _errorPort;
  Completer<void>? _workerExited;
  Future<void>? _disposal;
  ReceivePort? _runtimeOwnerPort;
  Isolate? _isolate;
  json_rpc.Peer? _peer;
  String? _databasePrefix;
  String? _databasePassphrase;
  String? _runtimeOwnerName;
  bool _accountsSupported = true;
  bool _accountsActive = false;
  int? _primaryAccountId;
  bool _isIoRunning = false;
  bool _ioDesired = false;
  bool _disposed = false;
  bool _logoutBlocked = false;
  Future<void>? _logoutStop;
  Future<void> Function(String databasePrefix, Map<String, String> paths)?
  _storageRelocationHandler;
  int? _requestedPrimaryAccountId;
  bool _workerInitialized = false;
  bool _workerSessionInitializedOnce = false;
  Future<void>? _exitRecovery;
  int _consecutiveExitRecoveries = 0;

  static const int _maxConsecutiveExitRecoveries = 3;

  @override
  void Function()? onRuntimeRestarted;
  final Map<int, String> _selfJids = {};

  @override
  Stream<DeltaCoreEvent> get events => _events.stream;

  @override
  String? get selfJid {
    final primaryAccountId = _primaryAccountId;
    if (primaryAccountId == null) {
      return null;
    }
    return selfJidForAccount(primaryAccountId);
  }

  @override
  bool get accountsSupported => _accountsSupported;

  @override
  bool get accountsActive => _accountsActive;

  @override
  int? get primaryAccountId => _primaryAccountId;

  @override
  bool get isIoRunning => _isIoRunning;

  @override
  bool get persistsAppStateInternally => false;

  @override
  void updateDatabaseOperationTracker(
    Future<T> Function<T>(Future<T> Function() operation)? tracker,
  ) {}

  @override
  void updateStorageRelocationHandler(
    Future<void> Function(String databasePrefix, Map<String, String> paths)
    handler,
  ) {
    _storageRelocationHandler = handler;
  }

  @override
  void updateEmailEncryptionBetaSettings(Map<String, bool> enabledByAddress) {
    _emailEncryptionBetaEnabledByAddress = Map<String, bool>.unmodifiable(
      enabledByAddress,
    );
    _sendBestEffort('updateEmailEncryptionBetaSettings', {
      'enabledByAddress': _emailEncryptionBetaEnabledByAddress,
    });
  }

  @override
  void hydrateAccountAddress({required String address, int? accountId}) {
    if (accountId != null) {
      _selfJids[accountId] = address;
    }
    _sendBestEffort('hydrateAccountAddress', {
      'address': address,
      'accountId': accountId,
    });
  }

  @override
  void setPrimaryAccountId(int? accountId) {
    if (accountId == DeltaAccountDefaults.legacyId) {
      throw ArgumentError.value(
        accountId,
        'accountId',
        'Legacy Delta account IDs cannot identify the primary account.',
      );
    }
    _requestedPrimaryAccountId = accountId;
    _primaryAccountId = accountId;
    _sendBestEffort('setPrimaryAccountId', {'accountId': accountId});
  }

  @override
  String? selfJidForAccount(int accountId) => _selfJids[accountId];

  @override
  void addEventListener(void Function(DeltaCoreEvent event) listener) {
    if (!_eventListeners.contains(listener)) {
      _eventListeners.add(listener);
    }
  }

  @override
  void removeEventListener(void Function(DeltaCoreEvent event) listener) {
    _eventListeners.remove(listener);
  }

  @override
  Future<void> ensureInitialized({
    required String databasePrefix,
    required String databasePassphrase,
  }) async {
    final disposal = _disposal;
    await disposal;
    if (_logoutBlocked && disposal == null) {
      throw const EmailDeltaWorkerRuntimeException(
        'Delta worker is logging out.',
      );
    }
    _disposal = null;
    _logoutStop = null;
    _logoutBlocked = false;
    _disposed = false;
    await _claimProcessRuntimeOwner(databasePrefix);
    await _ensureWorker(
      databasePrefix: databasePrefix,
      databasePassphrase: databasePassphrase,
    );
    await _ensureWorkerInitialized();
    _consecutiveExitRecoveries = 0;
    await _refreshState();
  }

  Future<void> _claimProcessRuntimeOwner(String databasePrefix) async {
    final ownerName = _emailDeltaRuntimeOwnerName(databasePrefix);
    if (_runtimeOwnerName == ownerName) {
      return;
    }
    _releaseProcessRuntimeOwner();

    for (var attempt = 0; attempt < 2; attempt++) {
      final port = ReceivePort('email-delta-runtime-owner');
      if (ui.IsolateNameServer.registerPortWithName(port.sendPort, ownerName)) {
        _runtimeOwnerName = ownerName;
        _runtimeOwnerPort = port;
        port.listen(_handleProcessRuntimeOwnerMessage);
        return;
      }
      port.close();

      final existingOwner = ui.IsolateNameServer.lookupPortByName(ownerName);
      if (existingOwner == null) {
        ui.IsolateNameServer.removePortNameMapping(ownerName);
        continue;
      }
      final released = await _requestPreviousProcessRuntimeOwnerRelease(
        existingOwner,
      );
      if (released) {
        continue;
      }
      final workerRelease = await _requestPreviousWorkerRuntimeOwnerRelease(
        databasePrefix,
      );
      switch (workerRelease) {
        case _RuntimeOwnerReleaseResult.released:
          ui.IsolateNameServer.removePortNameMapping(ownerName);
          continue;
        case _RuntimeOwnerReleaseResult.missing:
          throw const EmailDeltaWorkerRuntimeException(
            'Previous Delta worker runtime did not release native ownership; '
            'worker owner is not registered.',
          );
        case _RuntimeOwnerReleaseResult.refused:
          throw const EmailDeltaWorkerRuntimeException(
            'Previous Delta worker runtime did not release native ownership; '
            'worker owner refused release.',
          );
      }
    }

    throw const EmailDeltaWorkerRuntimeException(
      'Delta worker runtime ownership could not be claimed.',
    );
  }

  Future<bool> _requestPreviousProcessRuntimeOwnerRelease(
    SendPort existingOwner,
  ) async {
    final replyPort = ReceivePort('email-delta-runtime-owner-reply');
    try {
      existingOwner.send({'op': 'dispose', 'replyPort': replyPort.sendPort});
      final response = await replyPort.first.timeout(_runtimeOwnerTimeout);
      if (response is Map) {
        return response['released'] == true;
      }
      return false;
    } on TimeoutException {
      return false;
    } finally {
      replyPort.close();
    }
  }

  Future<_RuntimeOwnerReleaseResult> _requestPreviousWorkerRuntimeOwnerRelease(
    String databasePrefix,
  ) async {
    final workerOwner = ui.IsolateNameServer.lookupPortByName(
      _emailDeltaWorkerOwnerName(databasePrefix),
    );
    if (workerOwner == null) {
      return _RuntimeOwnerReleaseResult.missing;
    }
    return await _requestPreviousProcessRuntimeOwnerRelease(workerOwner)
        ? _RuntimeOwnerReleaseResult.released
        : _RuntimeOwnerReleaseResult.refused;
  }

  void _handleProcessRuntimeOwnerMessage(Object? message) {
    if (message is! Map || message['op'] != 'dispose') {
      return;
    }
    final replyPort = message['replyPort'];
    if (replyPort is! SendPort) {
      return;
    }
    unawaited(_releaseForNextProcessRuntimeOwner(replyPort));
  }

  Future<void> _releaseForNextProcessRuntimeOwner(SendPort replyPort) async {
    try {
      await dispose();
      replyPort.send({'released': true});
    } on Exception catch (error) {
      replyPort.send({'released': false, 'error': error.toString()});
    }
  }

  void _releaseProcessRuntimeOwner() {
    final ownerName = _runtimeOwnerName;
    _runtimeOwnerName = null;
    _runtimeOwnerPort?.close();
    _runtimeOwnerPort = null;
    if (ownerName != null) {
      ui.IsolateNameServer.removePortNameMapping(ownerName);
    }
  }

  Future<void> _ensureWorker({
    required String databasePrefix,
    required String databasePassphrase,
  }) async {
    if (!_acceptsRecovery) {
      throw const EmailDeltaWorkerRuntimeException('Delta worker is stopping.');
    }
    if (_peer != null &&
        _databasePrefix == databasePrefix &&
        _databasePassphrase == databasePassphrase) {
      return;
    }
    final starting = _startFuture;
    if (starting != null) {
      await starting;
      if (_peer != null &&
          _databasePrefix == databasePrefix &&
          _databasePassphrase == databasePassphrase) {
        return;
      }
    }
    if (!_acceptsRecovery) {
      throw const EmailDeltaWorkerRuntimeException('Delta worker is stopping.');
    }
    _startFuture = _startWorker(
      databasePrefix: databasePrefix,
      databasePassphrase: databasePassphrase,
    );
    try {
      await _startFuture;
    } finally {
      _startFuture = null;
    }
  }

  void _sendBestEffort(String op, Map<String, Object?> payload) {
    if (_peer == null) {
      return;
    }
    unawaited(_invokeBestEffort(op, payload));
  }

  Future<void> _startWorker({
    required String databasePrefix,
    required String databasePassphrase,
  }) async {
    await _stopWorker(clearInitialization: false);
    final deltaDatabaseFile = await _deltaDatabaseFileFor(databasePrefix);
    final receivePort = ReceivePort('email-delta-worker-main');
    if (_events.isClosed) {
      _events = StreamController<DeltaCoreEvent>.broadcast(sync: true);
    }
    _receivePort = receivePort;
    try {
      IsolateChannel<Object?> channel;
      final exited = Completer<void>();
      final exitPort = ReceivePort('email-delta-worker-exit');
      final errorPort = ReceivePort('email-delta-worker-error');
      exitPort.listen((_) {
        if (!exited.isCompleted) exited.complete();
        _handleUnexpectedWorkerExit();
      });
      errorPort.listen(_logWorkerError);
      _workerExited = exited;
      _exitPort = exitPort;
      _errorPort = errorPort;
      final debugWorkerStarter = _debugWorkerStarter;
      if (debugWorkerStarter == null) {
        _isolate = await Isolate.spawn<Map<String, Object?>>(
          _emailDeltaWorkerMain,
          _emailDeltaWorkerConfigMessage(
            mainPort: receivePort.sendPort,
            deltaDatabasePath: deltaDatabaseFile.path,
            databasePrefix: databasePrefix,
            databasePassphrase: databasePassphrase,
            emailEncryptionBetaEnabledByAddress:
                _emailEncryptionBetaEnabledByAddress,
            xmppSelfJid: _xmppSelfJidProvider?.call(),
          ),
          onExit: exitPort.sendPort,
          onError: errorPort.sendPort,
          debugName: 'email-delta-runtime',
        );
        channel = IsolateChannel<Object?>.connectReceive(receivePort);
      } else {
        final workerPort = await debugWorkerStarter(
          mainPort: receivePort.sendPort,
          exitPort: exitPort.sendPort,
          deltaDatabasePath: deltaDatabaseFile.path,
          databasePrefix: databasePrefix,
          databasePassphrase: databasePassphrase,
          emailEncryptionBetaEnabledByAddress:
              _emailEncryptionBetaEnabledByAddress,
          xmppSelfJid: _xmppSelfJidProvider?.call(),
        );
        channel = IsolateChannel<Object?>(receivePort, workerPort);
      }
      final peer = json_rpc.Peer.withoutJson(
        channel,
        onUnhandledError: (error, stackTrace) {
          _log.warning(
            'Delta worker channel error.',
            error,
            stackTrace as StackTrace?,
          );
        },
      );
      peer.registerMethod(_emailDeltaRpcAuthorizeSubmissionMethod, (
        json_rpc.Parameters params,
      ) async {
        final values = _decodedRpcParams(params);
        final requestId = values['requestId'];
        final accountId = values['accountId'];
        if (_logoutBlocked ||
            _disposed ||
            !identical(_peer, peer) ||
            requestId is! int ||
            accountId is! int) {
          return null;
        }
        final authorize = _submissionAuthorizers[requestId];
        if (authorize == null ||
            !await authorize(accountId) ||
            _logoutBlocked ||
            _disposed ||
            !identical(_peer, peer) ||
            !identical(_submissionAuthorizers[requestId], authorize)) {
          return null;
        }
        return {'authorized': true, 'mailbox': selfJidForAccount(accountId)};
      });
      peer.registerMethod(_emailDeltaRpcEventMethod, _handleWorkerEvent);
      peer.registerMethod(_emailDeltaRpcShutdownProgressMethod, (
        json_rpc.Parameters params,
      ) {
        final phase = _decodedRpcParams(params)['phase'];
        if (phase is String) {
          Logger(
            SafeLogging.profileTraceLoggerName,
          ).info('Email logout: $phase');
        }
      });
      peer.registerMethod(_emailDeltaRpcStorageRelocationMethod, (
        json_rpc.Parameters params,
      ) async {
        try {
          final values = _decodedRpcParams(params);
          final handler = _storageRelocationHandler;
          final prefix = values['databasePrefix'];
          if (prefix is! String || handler == null) {
            throw StateError('Email storage relocation has no active owner');
          }
          if (_disposed ||
              _logoutBlocked ||
              !identical(_peer, peer) ||
              prefix != _databasePrefix) {
            throw const EmailDeltaStorageRelocationCancelledException();
          }
          await handler(
            prefix,
            Map<String, String>.from(values['paths'] as Map),
          );
        } on EmailDeltaStorageRelocationCancelledException catch (error) {
          throw json_rpc.RpcException(
            json_rpc_error.SERVER_ERROR,
            _emailDeltaRpcErrorMessage(error),
            data: _emailDeltaRpcErrorPayload(error),
          );
        }
      });
      _peer = peer;
      unawaited(
        peer.listen().catchError((Object error, StackTrace stackTrace) {
          _log.fine('Delta worker channel closed.', error, stackTrace);
        }),
      );
      _databasePrefix = databasePrefix;
      _databasePassphrase = databasePassphrase;
      _workerInitialized = false;
      _log.info('Email Delta worker started.');
    } on Exception {
      await _stopWorker(requestDispose: false);
      rethrow;
    }
  }

  Future<void> _stopWorker({
    bool clearInitialization = true,
    bool requestDispose = true,
    bool drainNativeDisposal = false,
  }) async {
    _workerInitializationFuture = null;
    _workerInitialized = false;
    _isIoRunning = false;
    final peer = _peer;
    if (peer == null &&
        requestDispose &&
        drainNativeDisposal &&
        _workerExited != null) {
      throw const EmailDeltaWorkerRuntimeException(
        'Native disposal was not acknowledged.',
      );
    }
    _peer = null;
    if (peer != null && requestDispose) {
      try {
        final disposal = peer.sendRequest(
          _emailDeltaRpcMethod('dispose'),
          const <String, Object?>{},
        );
        if (drainNativeDisposal) {
          final exited = _workerExited;
          await Future.any([
            disposal,
            if (exited != null)
              exited.future.then<Object?>((_) {
                throw const EmailDeltaWorkerRuntimeException(
                  'Delta worker exited before acknowledging native disposal.',
                );
              }),
          ]).timeout(_requestTimeout);
        } else {
          await disposal.timeout(_emailDeltaWorkerDisposeTimeout);
        }
      } on Exception catch (error, stackTrace) {
        if (drainNativeDisposal) rethrow;
        _log.fine('Delta worker dispose request failed.', error, stackTrace);
      }
    }
    _exitPort?.close();
    _exitPort = null;
    _errorPort?.close();
    _errorPort = null;
    _workerExited = null;
    if (clearInitialization) {
      _databasePrefix = null;
      _databasePassphrase = null;
    }
    _isolate?.kill(priority: Isolate.beforeNextEvent);
    _isolate = null;
    if (peer != null && !peer.isClosed) {
      unawaited(
        peer.close().catchError((Object error, StackTrace stackTrace) {
          _log.fine('Delta worker peer close failed.', error, stackTrace);
        }),
      );
    }
    _receivePort?.close();
    _receivePort = null;
  }

  @visibleForTesting
  Future<void> debugStopWorkerPreservingInitializationForTest() =>
      _stopWorker(clearInitialization: false);

  void _handleWorkerEvent(json_rpc.Parameters params) {
    final decoded = _decodedRpcParams(params);
    final event = decoded['event'];
    if (event is! DeltaCoreEvent || _events.isClosed) {
      return;
    }
    _events.add(event);
    for (final listener in List.of(_eventListeners)) {
      listener(event);
    }
  }

  void _handleUnexpectedWorkerExit() {
    if (!_acceptsRecovery || _peer == null) {
      return;
    }
    final canRecover =
        _exitRecovery == null &&
        _consecutiveExitRecoveries < _maxConsecutiveExitRecoveries;
    if (!canRecover) {
      final budgetExhausted =
          _consecutiveExitRecoveries >= _maxConsecutiveExitRecoveries;
      _log.warning(
        budgetExhausted
            ? 'Email Delta worker keeps exiting; deferring to reprovisioning.'
            : 'Email Delta worker exited during recovery.',
      );
      unawaited(
        _stopWorker(
          clearInitialization: budgetExhausted,
          requestDispose: false,
        ),
      );
      return;
    }
    _consecutiveExitRecoveries += 1;
    _log.warning('Email Delta worker exited unexpectedly; recovering.');
    final recovery = () async {
      try {
        await _stopWorker(clearInitialization: false, requestDispose: false);
        await Future<void>.delayed(
          Duration(seconds: 1 << _consecutiveExitRecoveries),
        );
        await _recoverAfterUnresponsiveWorker();
      } on Exception catch (error, stackTrace) {
        _log.warning('Delta worker restart failed.', error, stackTrace);
      }
    }();
    _exitRecovery = recovery;
    unawaited(
      recovery.whenComplete(() {
        if (identical(_exitRecovery, recovery)) {
          _exitRecovery = null;
        }
      }),
    );
  }

  void _logWorkerError(Object? message) {
    final details = message is List ? message : [message];
    _log.warning('Email Delta worker error: ${details.join(' | ')}');
  }

  Future<T> _invoke<T>(
    String op,
    Map<String, Object?> payload, {
    Duration? timeout,
    void Function()? onDispatched,
    bool recoverOnTimeout = true,
  }) async {
    if (!_acceptsRecovery && !_allowsLogoutRequest(op)) {
      throw const EmailDeltaWorkerRuntimeException(
        'Delta worker is logging out.',
      );
    }
    if (_peer == null) {
      final starting = _startFuture;
      if (starting != null) {
        await starting;
      } else {
        if (!_acceptsRecovery) {
          throw const EmailDeltaWorkerRuntimeException(
            'Delta worker stopped during logout.',
          );
        }
        final prefix = _databasePrefix;
        final passphrase = _databasePassphrase;
        if (_disposed || prefix == null || passphrase == null) {
          throw const EmailDeltaWorkerRuntimeException(
            'Delta worker is not initialized.',
          );
        }
        await _ensureWorker(
          databasePrefix: prefix,
          databasePassphrase: passphrase,
        );
      }
    }
    await _ensureWorkerInitializedForRequest(op);
    if (!_acceptsRecovery && !_allowsLogoutRequest(op)) {
      throw const EmailDeltaWorkerRuntimeException(
        'Delta worker is logging out.',
      );
    }
    final peer = _peer;
    if (peer == null) {
      throw const EmailDeltaWorkerRuntimeException(
        'Delta worker is unavailable.',
      );
    }
    Object? result;
    try {
      final encodedPayload = _encodeEmailDeltaRpcValue(payload);
      onDispatched?.call();
      final request = peer.sendRequest(
        _emailDeltaRpcMethod(op),
        encodedPayload,
      );
      result =
          op == 'waitForConfigurationCompletion' ||
              (op == 'configureAccount' &&
                  payload['waitForNativeCompletion'] == true) ||
              op == 'removeAccount'
          ? await request
          : await request.timeout(timeout ?? _requestTimeout);
    } on TimeoutException catch (error, stackTrace) {
      if (recoverOnTimeout) {
        await _recoverAfterTimedOutRequest(op, error, stackTrace);
      }
      throw const EmailDeltaWorkerRuntimeException(
        'Delta worker request timed out.',
      );
    } on json_rpc.RpcException catch (error) {
      throw _emailDeltaRpcExceptionFromRpcError(error);
    } on StateError {
      throw const EmailDeltaWorkerRuntimeException('Delta worker stopped.');
    }
    return _decodeEmailDeltaRpcValue(result) as T;
  }

  Future<T> _withSubmissionAuthorization<T>(
    Future<bool> Function(int accountId)? authorize,
    Future<T> Function(int? requestId) submit,
  ) async {
    if (authorize == null) return submit(null);
    final requestId = _nextSubmissionAuthorizationId++;
    _submissionAuthorizers[requestId] = authorize;
    try {
      return await submit(requestId);
    } finally {
      _submissionAuthorizers.remove(requestId);
    }
  }

  Future<EmailSubmissionResult> _invokeSubmission(
    String op,
    Map<String, Object?> payload,
  ) async {
    var dispatched = false;
    try {
      return await _invoke<EmailSubmissionResult>(
        op,
        payload,
        onDispatched: () => dispatched = true,
      );
    } on EmailDeltaWorkerRuntimeException catch (error) {
      return dispatched
          ? EmailSubmissionUnknown(error)
          : EmailSubmissionNotSubmitted(error);
    } on DeltaSafeException catch (error) {
      return dispatched
          ? EmailSubmissionUnknown(error)
          : EmailSubmissionNotSubmitted(error);
    } on FileSystemException catch (error) {
      return dispatched
          ? EmailSubmissionUnknown(error)
          : EmailSubmissionNotSubmitted(error);
    } on TimeoutException catch (error) {
      return dispatched
          ? EmailSubmissionUnknown(error)
          : EmailSubmissionNotSubmitted(error);
    }
  }

  Future<void> _recoverAfterTimedOutRequest(
    String op,
    TimeoutException error,
    StackTrace stackTrace,
  ) async {
    if (!_acceptsRecovery) return;
    _log.warning(
      'Delta worker request timed out during $op; recovering.',
      error,
      stackTrace,
    );
    final activeRecovery = _exitRecovery;
    if (activeRecovery != null) {
      return;
    }
    final recovery = () async {
      try {
        if (!_acceptsRecovery) return;
        await _stopWorker(clearInitialization: false, requestDispose: false);
        await _recoverAfterUnresponsiveWorker();
      } on Exception catch (recoveryError, recoveryStackTrace) {
        _log.warning(
          'Delta worker timeout recovery failed.',
          recoveryError,
          recoveryStackTrace,
        );
      }
    }();
    _exitRecovery = recovery;
    try {
      await recovery;
    } finally {
      if (identical(_exitRecovery, recovery)) {
        _exitRecovery = null;
      }
    }
  }

  Future<void> _recoverAfterUnresponsiveWorker() async {
    final prefix = _databasePrefix;
    final passphrase = _databasePassphrase;
    if (prefix == null || passphrase == null || !_acceptsRecovery) {
      return;
    }
    await _ensureWorker(databasePrefix: prefix, databasePassphrase: passphrase);
    if (!_acceptsRecovery) {
      return;
    }
    await _ensureWorkerInitialized();
    if (!_acceptsRecovery) {
      return;
    }
    await _refreshStatePreservingSelfJids();
  }

  bool get _acceptsRecovery => !_disposed && !_logoutBlocked;

  Future<void> _replayRuntimeStateToWorker() async {
    final requestedPrimaryAccountId = _requestedPrimaryAccountId;
    if (requestedPrimaryAccountId != null) {
      await _invokeBestEffort('setPrimaryAccountId', {
        'accountId': requestedPrimaryAccountId,
      });
    }
    for (final entry in _selfJids.entries) {
      await _invokeBestEffort('hydrateAccountAddress', {
        'address': entry.value,
        'accountId': entry.key,
      });
    }
  }

  Future<void> _invokeBestEffort(
    String op,
    Map<String, Object?> payload,
  ) async {
    try {
      await _invoke<void>(op, payload);
    } on Exception catch (error, stackTrace) {
      _log.fine('Best-effort Delta worker $op failed.', error, stackTrace);
    }
  }

  Future<void> _refreshStatePreservingSelfJids() async {
    final preserved = Map<int, String>.of(_selfJids);
    await _refreshState();
    for (final entry in preserved.entries) {
      _selfJids.putIfAbsent(entry.key, () => entry.value);
    }
  }

  @visibleForTesting
  Future<void> debugRecoverUnresponsiveWorkerForTest() async {
    await _stopWorker(clearInitialization: false);
    await _recoverAfterUnresponsiveWorker();
  }

  Future<void> _ensureWorkerInitializedForRequest(String op) async {
    if (_workerInitialized ||
        (_logoutBlocked && _allowsLogoutRequest(op)) ||
        op == 'ensureInitialized' ||
        op == 'runtimeState') {
      return;
    }
    await _ensureWorkerInitialized();
  }

  Future<void> _ensureWorkerInitialized() async {
    if (_workerInitialized) {
      return;
    }
    final existing = _workerInitializationFuture;
    if (existing != null) {
      await existing;
      return;
    }
    final future = _initializeWorkerSession();
    _workerInitializationFuture = future;
    try {
      await future;
    } finally {
      if (identical(_workerInitializationFuture, future)) {
        _workerInitializationFuture = null;
      }
    }
  }

  Future<void> _initializeWorkerSession() async {
    final prefix = _databasePrefix;
    final passphrase = _databasePassphrase;
    if (prefix == null || passphrase == null) {
      throw const EmailDeltaWorkerRuntimeException(
        'Delta worker is not initialized.',
      );
    }
    await _invoke<void>('ensureInitialized', {
      'databasePrefix': prefix,
      'databasePassphrase': passphrase,
    }, timeout: _storageInitializationTimeout);
    if (!_acceptsRecovery) return;
    _workerInitialized = true;
    await _replayRuntimeStateToWorker();
    if (_acceptsRecovery && _ioDesired && !_isIoRunning) {
      await _invoke<void>('start', const {});
      _isIoRunning = true;
    }
    final isReinitialization = _workerSessionInitializedOnce;
    _workerSessionInitializedOnce = true;
    if (isReinitialization && _acceptsRecovery) {
      onRuntimeRestarted?.call();
    }
  }

  void _applyState(Map<String, Object?> state) {
    _accountsSupported = state['accountsSupported'] == true;
    _accountsActive = state['accountsActive'] == true;
    _primaryAccountId = _nullableIntValue(state['primaryAccountId']);
    _isIoRunning = state['isIoRunning'] == true;
    _selfJids
      ..clear()
      ..addAll(_selfJidsFromState(state['selfJids']));
  }

  Future<void> _refreshState() async {
    try {
      final state = await _invoke<Map<String, Object?>>(
        'runtimeState',
        const {},
      );
      _applyState(state);
    } on Exception catch (error, stackTrace) {
      _log.fine('Failed to refresh Delta worker state.', error, stackTrace);
    }
  }

  Map<int, String> _selfJidsFromState(Object? value) {
    if (value is! Map) {
      return const <int, String>{};
    }
    final result = <int, String>{};
    for (final entry in value.entries) {
      final id = int.tryParse(entry.key.toString());
      final jid = entry.value;
      if (id != null && jid is String) {
        result[id] = jid;
      }
    }
    return result;
  }

  @override
  Future<int?> authenticationSession({int? accountId}) async {
    final peer = _peer;
    if (accountId == null ||
        !_acceptsRecovery ||
        peer == null ||
        peer.isClosed) {
      return null;
    }
    try {
      final result = await peer
          .sendRequest(
            _emailDeltaRpcMethod('authenticationSession'),
            _encodeEmailDeltaRpcValue({'accountId': accountId}),
          )
          .timeout(_requestTimeout);
      if (!_acceptsRecovery || !identical(peer, _peer)) return null;
      return _decodeEmailDeltaRpcValue(result) as int?;
    } on TimeoutException {
      return null;
    } on json_rpc.RpcException catch (error, stackTrace) {
      final exception = _emailDeltaRpcExceptionFromRpcError(error);
      if (exception is EmailDeltaWorkerRuntimeException ||
          exception is DeltaStateException ||
          exception is DeltaAccountUnavailableException) {
        return null;
      }
      Error.throwWithStackTrace(exception, stackTrace);
    } on StateError {
      return null;
    }
  }

  @override
  Future<bool> isConfigured({int? accountId}) =>
      _invoke<bool>('isConfigured', {'accountId': accountId});

  @override
  Future<void> configureAccount({
    required String address,
    required String password,
    Map<String, String> additional = const {},
    int? accountId,
    bool waitForNativeCompletion = false,
  }) async {
    await _invoke<void>('configureAccount', {
      'address': address,
      'password': password,
      'additional': additional,
      'accountId': accountId,
      'waitForNativeCompletion': waitForNativeCompletion,
    }, timeout: const Duration(seconds: 90));
    await _refreshState();
    if (accountId != null) {
      _selfJids[accountId] = address;
    } else {
      final primaryAccountId = _primaryAccountId;
      if (primaryAccountId == null) {
        throw const EmailDeltaWorkerRuntimeException(
          'Delta primary account ID is unavailable after configuration.',
        );
      }
      _selfJids[primaryAccountId] = address;
    }
  }

  @override
  Future<void> waitForConfigurationCompletion() =>
      _invoke<void>('waitForConfigurationCompletion', const {});

  @override
  Future<void> cancelConfiguration() =>
      _invoke<void>('cancelConfiguration', const {});

  @override
  Future<void> start() async {
    if (!_acceptsRecovery) {
      throw const EmailDeltaWorkerRuntimeException('Delta worker is stopping.');
    }
    _ioDesired = true;
    await _ensureWorkerInitialized();
    if (!_isIoRunning) {
      await _invoke<void>('start', const {});
      _isIoRunning = true;
    }
    await _refreshState();
  }

  @override
  Future<void> stop() async {
    _ioDesired = false;
    if (_logoutBlocked && _peer == null && _workerExited == null) {
      await _startFuture;
      if (_peer == null) return;
    }
    await _invoke<void>('stop', const {});
    _isIoRunning = false;
    await _refreshState();
  }

  @override
  Future<void> stopEventDeliveryForLogout() {
    final pending = _logoutStop;
    if (pending != null) return pending;
    _logoutBlocked = true;
    _ioDesired = false;
    return _logoutStop = _sendLogoutStop();
  }

  Future<void> _sendLogoutStop() async {
    await _startFuture;
    final peer = _peer;
    if (peer == null) {
      if (_workerExited != null) {
        throw const EmailDeltaWorkerRuntimeException(
          'Delta worker exited during logout.',
        );
      }
      return;
    }
    final exited = _workerExited;
    try {
      await Future.any<Object?>([
        peer.sendRequest(
          _emailDeltaRpcMethod('stopEventDeliveryForLogout'),
          const <String, Object?>{},
        ),
        if (exited != null)
          exited.future.then<Object?>((_) {
            throw const EmailDeltaWorkerRuntimeException(
              'Delta worker exited before acknowledging logout stop.',
            );
          }),
      ]).timeout(_requestTimeout);
    } on TimeoutException {
      throw const EmailDeltaWorkerRuntimeException(
        'Delta worker logout stop timed out.',
      );
    } on json_rpc.RpcException catch (error) {
      throw _emailDeltaRpcExceptionFromRpcError(error);
    } on StateError {
      throw const EmailDeltaWorkerRuntimeException(
        'Delta worker stopped during logout.',
      );
    }
  }

  @override
  Future<void> dispose({bool requestWorkerDispose = true}) =>
      _disposal ??= _dispose(requestWorkerDispose: requestWorkerDispose);

  Future<void> _dispose({required bool requestWorkerDispose}) async {
    _disposed = true;
    _ioDesired = false;
    await _startFuture;
    await _stopWorker(
      requestDispose: requestWorkerDispose,
      drainNativeDisposal: true,
    );
    _releaseProcessRuntimeOwner();
    if (!_events.isClosed) {
      await _events.close();
    }
  }

  @override
  Future<bool> bootstrapFromCore({int? accountId}) =>
      _invoke<bool>('bootstrapFromCore', {'accountId': accountId});

  @override
  Future<void> refreshChatlistSnapshot({int? accountId}) =>
      _invoke<void>('refreshChatlistSnapshot', {'accountId': accountId});

  @override
  Future<void> notifyNetworkAvailable() =>
      _invoke<void>('notifyNetworkAvailable', const {});

  @override
  Future<void> notifyNetworkLost() =>
      _invoke<void>('notifyNetworkLost', const {});

  @override
  Future<bool> performAccountFetch(
    Duration timeout, {
    required int accountId,
  }) => _invoke<bool>('performAccountFetch', {
    'timeout': timeout,
    'accountId': accountId,
  }, timeout: timeout + _backgroundFetchRpcGracePeriod);

  @override
  Future<bool> performBackgroundFetch(
    Duration timeout, {
    int? linkedAccountId,
  }) => _invoke<bool>('performBackgroundFetch', {
    'timeout': timeout,
    'linkedAccountId': linkedAccountId,
  }, timeout: timeout + _backgroundFetchRpcGracePeriod);

  @override
  Future<bool> performExistingHistoryImportFetch(
    Duration timeout, {
    int? accountId,
  }) => _invoke<bool>('performExistingHistoryImportFetch', {
    'timeout': timeout,
    'accountId': accountId,
  }, timeout: timeout + _backgroundFetchRpcGracePeriod);

  @override
  Future<int?> connectivity({int? accountId}) =>
      _invoke<int?>('connectivity', {'accountId': accountId});

  @override
  Future<String?> connectivityDetails({int? accountId}) =>
      _invoke<String?>('connectivityDetails', {'accountId': accountId});

  @override
  Future<DeltaChatSendCapabilities> chatSendCapabilities({
    required int chatId,
    int? accountId,
  }) => _invoke<DeltaChatSendCapabilities>('chatSendCapabilities', {
    'chatId': chatId,
    'accountId': accountId,
  });

  @override
  Future<DeltaContactPublicKeyRemoval> removeContactPublicKey({
    required String address,
    required String fingerprint,
    required int contactId,
    required int chatId,
    int? accountId,
  }) => _invoke<DeltaContactPublicKeyRemoval>('removeContactPublicKey', {
    'address': address,
    'fingerprint': fingerprint,
    'contactId': contactId,
    'chatId': chatId,
    'accountId': accountId,
  });

  @override
  Future<List<int>> accountIds() async {
    final result = await _invoke<Map<String, Object?>>('accountIds', const {});
    _applyState(_mapValue(result['state']));
    return _intListValue(result['accountIds']);
  }

  @override
  Future<int> createAccount({bool closed = true}) async {
    final result = await _invoke<Map<String, Object?>>('createAccount', {
      'closed': closed,
    });
    _applyState(_mapValue(result['state']));
    return _intValue(result['accountId']);
  }

  @override
  Future<void> ensureAccountSession(int? accountId) async {
    final state = await _invoke<Map<String, Object?>>('ensureAccountSession', {
      'accountId': accountId,
    });
    _applyState(state);
  }

  @override
  Future<bool> removeAccount(int accountId) async {
    final result = await _invoke<Map<String, Object?>>('removeAccount', {
      'accountId': accountId,
    });
    _applyState(_mapValue(result['state']));
    return result['value'] == true;
  }

  @override
  Future<String?> getCoreConfig(String key, {int? accountId}) =>
      _invoke<String?>('getCoreConfig', {'key': key, 'accountId': accountId});

  @override
  Future<String?> getSenderDisplayName({required int accountId}) =>
      _invoke<String?>('getCoreConfig', {
        'key': EmailDeltaRuntime.senderDisplayNameConfigKey,
        'accountId': accountId,
      }, recoverOnTimeout: false);

  @override
  Future<String?> getOauth2Url({
    required String address,
    required String redirectUri,
    int? accountId,
  }) => _invoke<String?>('getOauth2Url', {
    'address': address,
    'redirectUri': redirectUri,
    'accountId': accountId,
  });

  @override
  Future<void> setCoreConfig({
    required String key,
    required String value,
    int? accountId,
  }) => _invoke<void>('setCoreConfig', {
    'key': key,
    'value': value,
    'accountId': accountId,
  });

  @override
  Future<bool> setCoreConfigIfSupported({
    required String key,
    required String value,
    int? accountId,
  }) => _invoke<bool>('setCoreConfigIfSupported', {
    'key': key,
    'value': value,
    'accountId': accountId,
  });

  @override
  Future<String> exportPrivateKey({
    required String address,
    required String passphrase,
    required bool create,
    required int accountId,
  }) => _invoke<String>('exportPrivateKey', {
    'address': address,
    'passphrase': passphrase,
    'create': create,
    'accountId': accountId,
  });

  @override
  Future<bool> importPrivateKey({
    required String address,
    required String passphrase,
    required String armored,
    required String fingerprint,
    required int accountId,
  }) => _invoke<bool>('importPrivateKey', {
    'address': address,
    'passphrase': passphrase,
    'armored': armored,
    'fingerprint': fingerprint,
    'accountId': accountId,
  });

  @override
  Future<DeltaOpenPgpKeyMetadata> inspectOpenPgpKey({
    required String armored,
    required String expectedAddress,
    required DeltaOpenPgpKeyKind expectedKind,
    int? accountId,
  }) => _invoke<DeltaOpenPgpKeyMetadata>('inspectOpenPgpKey', {
    'armored': armored,
    'expectedAddress': expectedAddress,
    'expectedKind': expectedKind,
    'accountId': accountId,
  });

  @override
  Future<DeltaContactPublicKeyImport> importContactPublicKey({
    required String address,
    required String displayName,
    required String armoredPublicKey,
    int? accountId,
  }) => _invoke<DeltaContactPublicKeyImport>('importContactPublicKey', {
    'address': address,
    'displayName': displayName,
    'armoredPublicKey': armoredPublicKey,
    'accountId': accountId,
  });

  @override
  Future<EmailDeltaImexResult> runImex({
    required int mode,
    required String path,
    int? accountId,
    Duration timeout = const Duration(minutes: 2),
  }) => _invoke<EmailDeltaImexResult>('runImex', {
    'mode': mode,
    'path': path,
    'accountId': accountId,
    'timeout': timeout,
  }, timeout: timeout + const Duration(seconds: 5));

  @override
  Future<void> cancelImex({int? accountId}) =>
      _invoke<void>('cancelImex', {'accountId': accountId});

  @override
  Future<EmailSubmissionResult> sendText({
    required int chatId,
    required String body,
    String? subject,
    String? shareId,
    String? localBodyOverride,
    String? htmlBody,
    String? quotingStanzaId,
    String? replyToRfc724Mid,
    bool allowAutomaticThreading = true,
    int? accountId,
    bool forcePlaintext = false,
    bool skipAutocrypt = false,
    Future<bool> Function(int accountId)? authorizeSubmission,
  }) => _withSubmissionAuthorization(
    authorizeSubmission,
    (requestId) => _invokeSubmission('sendText', {
      'chatId': chatId,
      'authorizationId': requestId,
      'body': body,
      'subject': subject,
      'shareId': shareId,
      'localBodyOverride': localBodyOverride,
      'htmlBody': htmlBody,
      'quotingStanzaId': quotingStanzaId,
      'replyToRfc724Mid': replyToRfc724Mid,
      'allowAutomaticThreading': allowAutomaticThreading,
      'accountId': accountId,
      'forcePlaintext': forcePlaintext,
      'skipAutocrypt': skipAutocrypt,
    }),
  );

  @override
  Future<EmailSubmissionResult> sendAttachment({
    required int chatId,
    required EmailAttachment attachment,
    String? subject,
    String? shareId,
    String? captionOverride,
    String? htmlCaption,
    String? quotingStanzaId,
    String? replyToRfc724Mid,
    bool allowAutomaticThreading = true,
    int? accountId,
    bool forcePlaintext = false,
    bool skipAutocrypt = false,
    Future<bool> Function(int accountId)? authorizeSubmission,
  }) => _withSubmissionAuthorization(
    authorizeSubmission,
    (requestId) => _invokeSubmission('sendAttachment', {
      'chatId': chatId,
      'authorizationId': requestId,
      'attachment': attachment,
      'subject': subject,
      'shareId': shareId,
      'captionOverride': captionOverride,
      'htmlCaption': htmlCaption,
      'quotingStanzaId': quotingStanzaId,
      'replyToRfc724Mid': replyToRfc724Mid,
      'allowAutomaticThreading': allowAutomaticThreading,
      'accountId': accountId,
      'forcePlaintext': forcePlaintext,
      'skipAutocrypt': skipAutocrypt,
    }),
  );

  @override
  Future<EmailSubmissionResult> sendCalendarAttachment({
    required int chatId,
    required EmailAttachment attachment,
    required CalendarMethod method,
    String? subject,
    String? shareId,
    String? captionOverride,
    String? htmlCaption,
    String? quotingStanzaId,
    int? quotedMessageId,
    String? replyToRfc724Mid,
    bool allowAutomaticThreading = true,
    int? accountId,
    bool forcePlaintext = false,
    bool skipAutocrypt = false,
    Future<bool> Function(int accountId)? authorizeSubmission,
  }) => _withSubmissionAuthorization(
    authorizeSubmission,
    (requestId) => _invokeSubmission('sendCalendarAttachment', {
      'chatId': chatId,
      'authorizationId': requestId,
      'attachment': attachment,
      'method': method.icsValue,
      'subject': subject,
      'shareId': shareId,
      'captionOverride': captionOverride,
      'htmlCaption': htmlCaption,
      'quotingStanzaId': quotingStanzaId,
      'quotedMessageId': quotedMessageId,
      'replyToRfc724Mid': replyToRfc724Mid,
      'allowAutomaticThreading': allowAutomaticThreading,
      'accountId': accountId,
      'forcePlaintext': forcePlaintext,
      'skipAutocrypt': skipAutocrypt,
    }),
  );

  @override
  Future<int> ensureChatForAddress({
    required String address,
    String? displayName,
    int? accountId,
  }) => _invoke<int>('ensureChatForAddress', {
    'address': address,
    'displayName': displayName,
    'accountId': accountId,
  });

  @override
  Future<int> createContact({
    required String address,
    String? displayName,
    int? accountId,
  }) => _invoke<int>('createContact', {
    'address': address,
    'displayName': displayName,
    'accountId': accountId,
  });

  @override
  Future<bool> blockContact(String address, {int? accountId}) => _invoke<bool>(
    'blockContact',
    {'address': address, 'accountId': accountId},
  );

  @override
  Future<bool> unblockContact(String address, {int? accountId}) =>
      _invoke<bool>('unblockContact', {
        'address': address,
        'accountId': accountId,
      });

  @override
  Future<bool> markNoticedChat(int chatId, {int? accountId}) => _invoke<bool>(
    'markNoticedChat',
    {'chatId': chatId, 'accountId': accountId},
  );

  @override
  Future<bool> markSeenMessages(List<int> messageIds, {int? accountId}) =>
      _invoke<bool>('markSeenMessages', {
        'messageIds': messageIds,
        'accountId': accountId,
      });

  @override
  Future<DeltaFreshMessageCount> getFreshMessageCountSafe(
    int chatId, {
    int? accountId,
  }) => _invoke<DeltaFreshMessageCount>('getFreshMessageCountSafe', {
    'chatId': chatId,
    'accountId': accountId,
  });

  @override
  Future<List<DeltaChatlistEntry>> getChatlist({
    int flags = 0,
    int? accountId,
  }) async {
    final result = await _invoke<List<Object?>>('getChatlist', {
      'flags': flags,
      'accountId': accountId,
    });
    return result.cast<DeltaChatlistEntry>().toList(growable: false);
  }

  @override
  Future<DeltaChat?> getChat(int chatId, {int? accountId}) =>
      _invoke<DeltaChat?>('getChat', {
        'chatId': chatId,
        'accountId': accountId,
      });

  @override
  Future<Map<int, List<int>>> getUnreadMessageIdsByChat({
    required int accountId,
    int? chatId,
    String? senderAddress,
  }) async {
    final result = await _invoke<Map<String, Object?>>(
      'getUnreadMessageIdsByChat',
      {
        'accountId': accountId,
        'chatId': chatId,
        'senderAddress': senderAddress,
      },
    );
    return {
      for (final entry in result.entries)
        int.parse(entry.key): (entry.value as List).cast<int>(),
    };
  }

  @override
  Future<List<int>> getFreshMessageIds({int? accountId}) =>
      _invoke<List<int>>('getFreshMessageIds', {'accountId': accountId});

  @override
  Future<String> fetchMailboxHistory({
    required int accountId,
    required Map<String, Object?> request,
  }) => _invoke<String>('fetchMailboxHistory', {
    'accountId': accountId,
    'request': request,
  });

  @override
  Future<String> fetchInboxHistoryPage({
    required int accountId,
    required int limit,
  }) => _invoke<String>('fetchInboxHistoryPage', {
    'accountId': accountId,
    'limit': limit,
  });

  @override
  Future<int> maxMessageId({int? accountId}) =>
      _invoke<int>('maxMessageId', {'accountId': accountId});

  @override
  Future<List<int>> messageIdsAfter({
    required int afterId,
    required int limit,
    int? accountId,
  }) => _invoke<List<int>>('messageIdsAfter', {
    'afterId': afterId,
    'limit': limit,
    'accountId': accountId,
  });

  @override
  Future<bool> canDeleteMessages(
    List<int> messageIds, {
    required int accountId,
  }) => _invoke<bool>('canDeleteMessages', {
    'messageIds': messageIds,
    'accountId': accountId,
  });

  @override
  Future<bool> deleteMessages(List<int> messageIds, {int? accountId}) =>
      _invoke<bool>('deleteMessages', {
        'messageIds': messageIds,
        'accountId': accountId,
      });

  @override
  Future<List<int>> getChatMessageIds({
    required int chatId,
    int? beforeMessageId,
    int? accountId,
  }) => _invoke<List<int>>('getChatMessageIds', {
    'chatId': chatId,
    'beforeMessageId': beforeMessageId,
    'accountId': accountId,
  });

  @override
  Future<void> hydrateMessages(List<int> messageIds, {int? accountId}) =>
      _invoke<void>('hydrateMessages', {
        'messageIds': messageIds,
        'accountId': accountId,
      });

  @override
  Future<bool> setChatVisibility({
    required int chatId,
    required int visibility,
    int? accountId,
  }) => _invoke<bool>('setChatVisibility', {
    'chatId': chatId,
    'visibility': visibility,
    'accountId': accountId,
  });

  @override
  Future<bool> downloadFullMessage(int messageId, {int? accountId}) =>
      _invoke<bool>('downloadFullMessage', {
        'messageId': messageId,
        'accountId': accountId,
      });

  @override
  Future<bool> resendMessages(
    List<int> messageIds, {
    int? accountId,
    Future<bool> Function(int accountId)? authorizeSubmission,
  }) => _withSubmissionAuthorization(
    authorizeSubmission,
    (requestId) => _invoke<bool>('resendMessages', {
      'messageIds': messageIds,
      'accountId': accountId,
      'authorizationId': requestId,
    }),
  );

  @override
  Future<EmailSubmissionResult> sendTextWithQuote({
    required int chatId,
    required String body,
    required int quotedMessageId,
    String? quotedStanzaId,
    String? subject,
    String? htmlBody,
    int? accountId,
    bool forcePlaintext = false,
    bool skipAutocrypt = false,
  }) => _invokeSubmission('sendTextWithQuote', {
    'chatId': chatId,
    'body': body,
    'quotedMessageId': quotedMessageId,
    'quotedStanzaId': quotedStanzaId,
    'subject': subject,
    'htmlBody': htmlBody,
    'accountId': accountId,
    'forcePlaintext': forcePlaintext,
    'skipAutocrypt': skipAutocrypt,
  });

  @override
  Future<DeltaQuotedMessage?> getQuotedMessage(
    int messageId, {
    int? accountId,
  }) => _invoke<DeltaQuotedMessage?>('getQuotedMessage', {
    'messageId': messageId,
    'accountId': accountId,
  });

  @override
  Future<int?> getReplyParentId(int messageId, {required int accountId}) =>
      _invoke<int?>('getReplyParentId', {
        'messageId': messageId,
        'accountId': accountId,
      });

  @override
  Future<bool> setDraft({
    required int chatId,
    DeltaMessage? message,
    int? accountId,
  }) => _invoke<bool>('setDraft', {
    'chatId': chatId,
    'message': message,
    'accountId': accountId,
  });

  @override
  Future<DeltaMessage?> getDraft(int chatId, {int? accountId}) =>
      _invoke<DeltaMessage?>('getDraft', {
        'chatId': chatId,
        'accountId': accountId,
      });

  @override
  Future<DeltaMessage?> getMessage(int messageId, {int? accountId}) =>
      _invoke<DeltaMessage?>('getMessage', {
        'messageId': messageId,
        'accountId': accountId,
      });

  @override
  Future<DeltaMessageStatus?> getMessageStatus(
    int messageId, {
    int? accountId,
  }) => _invoke<DeltaMessageStatus?>('getMessageStatus', {
    'messageId': messageId,
    'accountId': accountId,
  });

  @override
  Future<List<DeltaMessage>> getMessages(
    List<int> messageIds, {
    int? accountId,
  }) async {
    final result = await _invoke<List<Object?>>('getMessages', {
      'messageIds': messageIds,
      'accountId': accountId,
    });
    return result.whereType<DeltaMessage>().toList(growable: false);
  }

  @override
  Future<List<DeltaMessageStatus>> getMessageStatuses(
    List<int> messageIds, {
    int? accountId,
  }) async {
    final result = await _invoke<List<Object?>>('getMessageStatuses', {
      'messageIds': messageIds,
      'accountId': accountId,
    });
    return result.whereType<DeltaMessageStatus>().toList(growable: false);
  }

  @override
  Future<String?> getMessageMimeHeaders(int messageId, {int? accountId}) =>
      _invoke<String?>('getMessageMimeHeaders', {
        'messageId': messageId,
        'accountId': accountId,
      });

  @override
  Future<DeltaOriginalRecipients?> getMessageOriginalRecipients(
    int messageId, {
    int? accountId,
  }) async {
    try {
      return await _invoke<DeltaOriginalRecipients?>(
        'getMessageOriginalRecipients',
        {'messageId': messageId, 'accountId': accountId},
      );
    } on EmailDeltaWorkerRuntimeException {
      return null;
    }
  }

  @override
  Future<String?> getMessageReplyHeaders(
    int messageId, {
    required int accountId,
  }) => _invoke<String?>('getMessageReplyHeaders', {
    'messageId': messageId,
    'accountId': accountId,
  });

  @override
  Future<String?> getMessageRfc724Mid(int messageId, {int? accountId}) =>
      _invoke<String?>('getMessageRfc724Mid', {
        'messageId': messageId,
        'accountId': accountId,
      });

  @override
  Future<List<int>> getMessageIdsByRfc724Mid(
    int messageId, {
    int? accountId,
  }) async {
    final values = await _invoke<List<Object?>>('getMessageIdsByRfc724Mid', {
      'messageId': messageId,
      'accountId': accountId,
    });
    return values.whereType<int>().toList(growable: false);
  }

  @override
  Future<Map<String, Object?>> getProviderSpamState(
    int messageId, {
    required int accountId,
  }) async {
    final result = await _invoke<Map<String, Object?>>('getProviderSpamState', {
      'messageId': messageId,
      'accountId': accountId,
    });
    return result;
  }

  @override
  Future<List<Map<String, Object?>>> getProviderSpamStates({
    required int afterMessageId,
    required int limit,
    required int accountId,
  }) async {
    final result = await _invoke<List<Object?>>('getProviderSpamStates', {
      'afterMessageId': afterMessageId,
      'limit': limit,
      'accountId': accountId,
    });
    return result
        .map((state) => Map<String, Object?>.from(state as Map))
        .toList(growable: false);
  }

  @override
  Future<void> queueProviderSpamMove(
    int messageId, {
    required int accountId,
    required bool spam,
  }) => _invoke<void>('queueProviderSpamMove', {
    'messageId': messageId,
    'accountId': accountId,
    'spam': spam,
  });

  @override
  Future<String?> getMessageInfo(int messageId, {int? accountId}) =>
      _invoke<String?>('getMessageInfo', {
        'messageId': messageId,
        'accountId': accountId,
      });

  @override
  Future<String?> getMessageDebugInfo(int messageId, {int? accountId}) =>
      _invoke<String?>('getMessageDebugInfo', {
        'messageId': messageId,
        'accountId': accountId,
      });

  @override
  Future<String?> getMessageFullHtml(int messageId, {int? accountId}) =>
      _invoke<String?>('getMessageFullHtml', {
        'messageId': messageId,
        'accountId': accountId,
      });

  @override
  Future<DeltaMessageRfc822Body?> getMessageRfc822Body(
    int messageId, {
    int? accountId,
  }) => _invoke<DeltaMessageRfc822Body?>('getMessageRfc822Body', {
    'messageId': messageId,
    'accountId': accountId,
  });

  @override
  Future<List<int>> getContactIds({
    int flags = 0,
    String? query,
    int? accountId,
  }) => _invoke<List<int>>('getContactIds', {
    'flags': flags,
    'query': query,
    'accountId': accountId,
  });

  @override
  Future<List<int>> getBlockedContactIds({int? accountId}) =>
      _invoke<List<int>>('getBlockedContactIds', {'accountId': accountId});

  @override
  Future<bool> deleteContact(int contactId, {int? accountId}) => _invoke<bool>(
    'deleteContact',
    {'contactId': contactId, 'accountId': accountId},
  );

  @override
  Future<DeltaContact?> getContact(int contactId, {int? accountId}) =>
      _invoke<DeltaContact?>('getContact', {
        'contactId': contactId,
        'accountId': accountId,
      });

  @override
  Future<void> deleteStorageArtifacts({String? databasePrefix}) =>
      _invoke<void>('deleteStorageArtifacts', {
        'databasePrefix': databasePrefix,
      });
}

@pragma('vm:entry-point')
void _emailDeltaWorkerMain(Map<String, Object?> config) {
  _EmailDeltaWorkerServer(config).start();
}

@visibleForTesting
({SendPort port, Future<void> Function() close})
debugStartEmailDeltaWorkerForTest({
  required SendPort mainPort,
  required String databasePrefix,
  required String databasePassphrase,
  required String deltaDatabasePath,
  required EmailDeltaTransport transport,
}) {
  final receive = ReceivePort('email-delta-test-server');
  final server = _EmailDeltaWorkerServer(
    _emailDeltaWorkerConfigMessage(
      mainPort: mainPort,
      databasePrefix: databasePrefix,
      databasePassphrase: databasePassphrase,
      deltaDatabasePath: deltaDatabasePath,
      emailEncryptionBetaEnabledByAddress: const {},
      xmppSelfJid: null,
    ),
    transport: transport,
  );
  server.start(channel: IsolateChannel<Object?>(receive, mainPort));
  return (
    port: receive.sendPort,
    close: () async {
      await server._peer?.close();
      receive.close();
    },
  );
}

final class _EmailDeltaWorkerServer {
  _EmailDeltaWorkerServer(
    Map<String, Object?> config, {
    EmailDeltaTransport? transport,
  }) : _mainPort = config['mainPort'] as SendPort,
       _deltaDatabasePath = config['deltaDatabasePath'] as String,
       _databasePrefix = config['databasePrefix'] as String,
       _workerOwnerName = config['workerOwnerName'] as String,
       _emailEncryptionBetaEnabledByAddress = _boolMapValue(
         config['emailEncryptionBetaEnabledByAddress'],
       ),
       _xmppSelfJid = config['xmppSelfJid'] as String? {
    _transport =
        transport ??
        EmailDeltaTransport(
          databaseBuilder: _databaseBuilder,
          deltaDatabaseFileBuilder: _deltaDatabaseFileForPrefix,
          xmppSelfJidProvider: () => _xmppSelfJid,
          persistEvents: false,
          useAccounts: true,
          onShutdownProgress: _reportShutdownProgress,
        );
    _transport.updateEmailEncryptionBetaSettings(
      _emailEncryptionBetaEnabledByAddress,
    );
    _transport.updateStorageRelocationHandler((prefix, paths) async {
      final peer = _peer;
      if (peer == null) {
        throw const EmailDeltaStorageRelocationCancelledException();
      }
      if (prefix != _databasePrefix) {
        throw StateError('Email storage relocation channel is unavailable');
      }
      try {
        await peer.sendRequest(_emailDeltaRpcStorageRelocationMethod, {
          'databasePrefix': prefix,
          'paths': paths,
        });
      } on json_rpc.RpcException catch (error) {
        throw _emailDeltaRpcExceptionFromRpcError(error);
      }
    });
    _transport.addEventListener((event) {
      _peer?.sendNotification(_emailDeltaRpcEventMethod, {
        'event': _encodeEmailDeltaRpcValue(event),
      });
    });
  }

  final SendPort _mainPort;
  final String _deltaDatabasePath;
  final String _databasePrefix;
  final String _workerOwnerName;
  final Map<String, bool> _emailEncryptionBetaEnabledByAddress;
  late final EmailDeltaTransport _transport;
  final String? _xmppSelfJid;
  ReceivePort? _workerOwnerPort;
  json_rpc.Peer? _peer;
  int _activeRequests = 0;
  Completer<void>? _idleCompleter;
  Completer<void>? _gateOpened;
  bool _exclusiveGateClosed = false;
  Future<void> _exclusiveTail = Future<void>.value();
  Future<void>? _logoutCancellation;
  Future<void>? _disposal;
  final Stopwatch _shutdownElapsed = Stopwatch();

  void _reportShutdownProgress(String phase) {
    final peer = _peer;
    if (peer == null || peer.isClosed) return;
    peer.sendNotification(_emailDeltaRpcShutdownProgressMethod, {
      'phase':
          '$phase elapsedMs=${_shutdownElapsed.elapsedMilliseconds} activeRequests=$_activeRequests',
    });
  }

  static const Set<String> _exclusiveOps = {
    'dispose',
    'ensureInitialized',
    'start',
    'stop',
    'stopEventDeliveryForLogout',
  };

  void start({IsolateChannel<Object?>? channel}) {
    _registerWorkerOwner();
    final peer = json_rpc.Peer.withoutJson(
      channel ?? IsolateChannel<Object?>.connectSend(_mainPort),
    );
    peer.registerFallback(_handleRpc);
    _peer = peer;
    unawaited(peer.listen());
  }

  void _registerWorkerOwner() {
    final port = ReceivePort('email-delta-worker-owner');
    if (!ui.IsolateNameServer.registerPortWithName(
      port.sendPort,
      _workerOwnerName,
    )) {
      port.close();
      return;
    }
    _workerOwnerPort = port;
    port.listen(_handleWorkerOwnerMessage);
  }

  void _handleWorkerOwnerMessage(Object? message) {
    if (message is! Map || message['op'] != 'dispose') {
      return;
    }
    final replyPort = message['replyPort'];
    if (replyPort is! SendPort) {
      return;
    }
    unawaited(_releaseForNextRuntimeOwner(replyPort));
  }

  Future<void> _releaseForNextRuntimeOwner(SendPort replyPort) async {
    try {
      await _disposeForNextRuntimeOwner();
      replyPort.send({'released': true});
      await _peer?.close();
    } on Exception catch (error) {
      replyPort.send({'released': false, 'error': error.toString()});
    }
  }

  Future<void> _disposeForNextRuntimeOwner() async {
    await _dispatchOperation('dispose', const {});
  }

  void _releaseWorkerOwner() {
    ui.IsolateNameServer.removePortNameMapping(_workerOwnerName);
    _workerOwnerPort?.close();
    _workerOwnerPort = null;
  }

  Future<XmppDatabase> _databaseBuilder() async {
    throw StateError('Delta worker cannot access the Axichat database.');
  }

  Future<File> _deltaDatabaseFileForPrefix(String prefix) async {
    if (prefix == _databasePrefix) {
      return File(_deltaDatabasePath);
    }
    final normalized = normalizeAppOwnedPathSegment('${prefix}_email');
    return File(
      p.join(p.dirname(_deltaDatabasePath), '$normalized.axichat.drift'),
    );
  }

  Future<void> dispose() => _disposal ??= _dispose();

  Future<void> _dispose() async {
    _reportShutdownProgress('worker disposal started');
    await _transport.dispose();
    _releaseWorkerOwner();
    _reportShutdownProgress('worker disposal acknowledged');
  }

  Future<Object?> _handleRpc(json_rpc.Parameters params) async {
    final op = _opFromRpcMethod(params.method);
    if (op == null) {
      throw json_rpc.RpcException.methodNotFound(params.method);
    }
    try {
      return _encodeEmailDeltaRpcValue(await _dispatchTracked(op, params));
    } on json_rpc.RpcException {
      rethrow;
    } catch (error) {
      throw json_rpc.RpcException(
        json_rpc_error.SERVER_ERROR,
        _emailDeltaRpcErrorMessage(error),
        data: _emailDeltaRpcErrorPayload(error),
      );
    }
  }

  Future<Object?> _dispatchTracked(String op, json_rpc.Parameters params) {
    return _dispatchOperation(op, _decodedRpcParams(params));
  }

  Future<Object?> _dispatchOperation(String op, Map<String, Object?> payload) {
    if (op == 'stopEventDeliveryForLogout' || op == 'dispose') {
      _shutdownElapsed.start();
      _logoutCancellation ??= _transport.requestLogoutCancellation();
    }
    if (_logoutCancellation != null && !_allowsLogoutRequest(op)) {
      throw const EmailDeltaWorkerRuntimeException(
        'Delta worker is logging out.',
      );
    }
    if (op == 'cancelConfiguration') return _transport.cancelConfiguration();
    if (!_exclusiveOps.contains(op)) {
      return _runShared(op, payload);
    }
    final previous = _exclusiveTail;
    final run = () async {
      try {
        final drained = () async {
          await previous;
          _exclusiveGateClosed = true;
          if (_logoutCancellation != null) {
            _reportShutdownProgress('request drain started');
          }
          await _whenRequestsIdle();
        }();
        await Future.wait<void>([drained, ?_logoutCancellation]);
        if (_logoutCancellation != null) {
          _reportShutdownProgress('request drain finished');
          if (!_allowsLogoutRequest(op)) {
            throw const EmailDeltaWorkerRuntimeException(
              'Delta worker is logging out.',
            );
          }
        }
        return await _dispatch(op, payload);
      } finally {
        _exclusiveGateClosed = false;
        _gateOpened?.complete();
        _gateOpened = null;
      }
    }();
    _exclusiveTail = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<Object?> _runShared(String op, Map<String, Object?> payload) async {
    while (_exclusiveGateClosed) {
      final gate = _gateOpened ??= Completer<void>();
      await gate.future;
    }
    if (_logoutCancellation != null && !_allowsLogoutRequest(op)) {
      throw const EmailDeltaWorkerRuntimeException(
        'Delta worker is logging out.',
      );
    }
    _activeRequests += 1;
    try {
      return await _dispatch(op, payload);
    } finally {
      _activeRequests -= 1;
      if (_activeRequests == 0) {
        _idleCompleter?.complete();
        _idleCompleter = null;
      }
    }
  }

  Future<void> _whenRequestsIdle() async {
    while (_activeRequests > 0) {
      final completer = _idleCompleter ??= Completer<void>();
      await completer.future;
    }
  }

  Future<bool> Function(int)? _submissionAuthorizer(
    Map<String, Object?> payload,
  ) {
    final requestId = payload['authorizationId'] as int?;
    if (requestId == null) return null;
    return (accountId) async {
      final peer = _peer;
      if (_logoutCancellation != null || peer == null) return false;
      final Object? response;
      try {
        response = await peer
            .sendRequest(_emailDeltaRpcAuthorizeSubmissionMethod, {
              'requestId': requestId,
              'accountId': accountId,
            })
            .timeout(const Duration(seconds: 5));
      } on TimeoutException {
        return false;
      } on json_rpc.RpcException {
        return false;
      } on StateError {
        return false;
      }
      if (_logoutCancellation != null || !identical(peer, _peer)) return false;
      return switch (response) {
        {'authorized': true, 'mailbox': final String mailbox} =>
          sameNormalizedAddressValue(
            mailbox,
            _transport.selfJidForAccount(accountId),
          ),
        _ => false,
      };
    };
  }

  Future<Object?> _dispatch(String op, Map<String, Object?> payload) async {
    switch (op) {
      case 'runtimeState':
        return _runtimeState();
      case 'updateEmailEncryptionBetaSettings':
        _transport.updateEmailEncryptionBetaSettings(
          (payload['enabledByAddress'] as Map).cast<String, bool>(),
        );
        return null;
      case 'hydrateAccountAddress':
        _transport.hydrateAccountAddress(
          address: payload['address'] as String,
          accountId: payload['accountId'] as int?,
        );
        return null;
      case 'setPrimaryAccountId':
        _transport.setPrimaryAccountId(payload['accountId'] as int?);
        return null;
      case 'ensureInitialized':
        await _transport.ensureInitialized(
          databasePrefix: payload['databasePrefix'] as String,
          databasePassphrase: payload['databasePassphrase'] as String,
        );
        await _transport.accountIds();
        return null;
      case 'authenticationSession':
        return _transport.authenticationSession(
          accountId: payload['accountId'] as int?,
        );
      case 'isConfigured':
        return _transport.isConfigured(accountId: payload['accountId'] as int?);
      case 'configureAccount':
        await _transport.configureAccount(
          address: payload['address'] as String,
          password: payload['password'] as String,
          additional: (payload['additional'] as Map).cast<String, String>(),
          accountId: payload['accountId'] as int?,
          waitForNativeCompletion: payload['waitForNativeCompletion'] == true,
        );
        return null;
      case 'waitForConfigurationCompletion':
        await _transport.waitForConfigurationCompletion();
        return null;
      case 'cancelConfiguration':
        await _transport.cancelConfiguration();
        return null;
      case 'start':
        await _transport.start();
        return null;
      case 'stop':
        await _transport.stop();
        return null;
      case 'stopEventDeliveryForLogout':
        await _transport.stopEventDeliveryForLogout();
        return null;
      case 'dispose':
        await dispose();
        return null;
      case 'bootstrapFromCore':
        return _transport.bootstrapFromCore(
          accountId: payload['accountId'] as int?,
        );
      case 'refreshChatlistSnapshot':
        await _transport.refreshChatlistSnapshot(
          accountId: payload['accountId'] as int?,
        );
        return null;
      case 'notifyNetworkAvailable':
        await _transport.notifyNetworkAvailable();
        return null;
      case 'notifyNetworkLost':
        await _transport.notifyNetworkLost();
        return null;
      case 'performAccountFetch':
        return _transport.performAccountFetch(
          payload['timeout'] as Duration,
          accountId: payload['accountId'] as int,
        );
      case 'performBackgroundFetch':
        return _transport.performBackgroundFetch(
          payload['timeout'] as Duration,
          linkedAccountId: payload['linkedAccountId'] as int?,
        );
      case 'performExistingHistoryImportFetch':
        return _transport.performExistingHistoryImportFetch(
          payload['timeout'] as Duration,
          accountId: payload['accountId'] as int?,
        );
      case 'connectivity':
        return _transport.connectivity(accountId: payload['accountId'] as int?);
      case 'connectivityDetails':
        return _transport.connectivityDetails(
          accountId: payload['accountId'] as int?,
        );
      case 'chatSendCapabilities':
        return _transport.chatSendCapabilities(
          chatId: payload['chatId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'removeContactPublicKey':
        return _transport.removeContactPublicKey(
          address: payload['address'] as String,
          fingerprint: payload['fingerprint'] as String,
          contactId: payload['contactId'] as int,
          chatId: payload['chatId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'accountIds':
        final ids = await _transport.accountIds();
        return {'accountIds': ids, 'state': _runtimeState(accountIds: ids)};
      case 'createAccount':
        final accountId = await _transport.createAccount(
          closed: payload['closed'] as bool,
        );
        return {
          'accountId': accountId,
          'state': _runtimeState(accountIds: <int>[accountId]),
        };
      case 'ensureAccountSession':
        await _transport.ensureAccountSession(payload['accountId'] as int?);
        return _runtimeState(
          accountIds: _singleAccountId(payload['accountId'] as int?),
        );
      case 'removeAccount':
        final removed = await _transport.removeAccount(
          payload['accountId'] as int,
        );
        return {'value': removed, 'state': _runtimeState()};
      case 'getCoreConfig':
        return _transport.getCoreConfig(
          payload['key'] as String,
          accountId: payload['accountId'] as int?,
        );
      case 'getOauth2Url':
        return _transport.getOauth2Url(
          address: payload['address'] as String,
          redirectUri: payload['redirectUri'] as String,
          accountId: payload['accountId'] as int?,
        );
      case 'setCoreConfig':
        await _transport.setCoreConfig(
          key: payload['key'] as String,
          value: payload['value'] as String,
          accountId: payload['accountId'] as int?,
        );
        return null;
      case 'setCoreConfigIfSupported':
        return _transport.setCoreConfigIfSupported(
          key: payload['key'] as String,
          value: payload['value'] as String,
          accountId: payload['accountId'] as int?,
        );
      case 'exportPrivateKey':
        return _transport.exportPrivateKey(
          address: payload['address'] as String,
          passphrase: payload['passphrase'] as String,
          create: payload['create'] as bool,
          accountId: payload['accountId'] as int,
        );
      case 'importPrivateKey':
        return _transport.importPrivateKey(
          address: payload['address'] as String,
          passphrase: payload['passphrase'] as String,
          armored: payload['armored'] as String,
          fingerprint: payload['fingerprint'] as String,
          accountId: payload['accountId'] as int,
        );
      case 'inspectOpenPgpKey':
        return _transport.inspectOpenPgpKey(
          armored: payload['armored'] as String,
          expectedAddress: payload['expectedAddress'] as String,
          expectedKind: payload['expectedKind'] as DeltaOpenPgpKeyKind,
          accountId: payload['accountId'] as int?,
        );
      case 'importContactPublicKey':
        return _transport.importContactPublicKey(
          address: payload['address'] as String,
          displayName: payload['displayName'] as String,
          armoredPublicKey: payload['armoredPublicKey'] as String,
          accountId: payload['accountId'] as int?,
        );
      case 'runImex':
        return _transport.runImex(
          mode: payload['mode'] as int,
          path: payload['path'] as String,
          accountId: payload['accountId'] as int?,
          timeout: payload['timeout'] as Duration,
        );
      case 'cancelImex':
        await _transport.cancelImex(accountId: payload['accountId'] as int?);
        return null;
      case 'sendText':
        return _transport.sendText(
          chatId: payload['chatId'] as int,
          body: payload['body'] as String,
          subject: payload['subject'] as String?,
          shareId: payload['shareId'] as String?,
          localBodyOverride: payload['localBodyOverride'] as String?,
          htmlBody: payload['htmlBody'] as String?,
          quotingStanzaId: payload['quotingStanzaId'] as String?,
          replyToRfc724Mid: payload['replyToRfc724Mid'] as String?,
          allowAutomaticThreading: payload['allowAutomaticThreading'] as bool,
          accountId: payload['accountId'] as int?,
          authorizeSubmission: _submissionAuthorizer(payload),
          forcePlaintext: payload['forcePlaintext'] as bool,
          skipAutocrypt: payload['skipAutocrypt'] as bool,
        );
      case 'sendAttachment':
        return _transport.sendAttachment(
          chatId: payload['chatId'] as int,
          attachment: payload['attachment'] as EmailAttachment,
          subject: payload['subject'] as String?,
          shareId: payload['shareId'] as String?,
          captionOverride: payload['captionOverride'] as String?,
          htmlCaption: payload['htmlCaption'] as String?,
          quotingStanzaId: payload['quotingStanzaId'] as String?,
          replyToRfc724Mid: payload['replyToRfc724Mid'] as String?,
          allowAutomaticThreading: payload['allowAutomaticThreading'] as bool,
          accountId: payload['accountId'] as int?,
          authorizeSubmission: _submissionAuthorizer(payload),
          forcePlaintext: payload['forcePlaintext'] as bool,
          skipAutocrypt: payload['skipAutocrypt'] as bool,
        );
      case 'sendCalendarAttachment':
        final method = CalendarMethod.fromIcsValue(
          payload['method'] as String?,
        );
        if (method == null) {
          throw const FormatException('Missing calendar METHOD');
        }
        return _transport.sendCalendarAttachment(
          chatId: payload['chatId'] as int,
          attachment: payload['attachment'] as EmailAttachment,
          method: method,
          subject: payload['subject'] as String?,
          shareId: payload['shareId'] as String?,
          captionOverride: payload['captionOverride'] as String?,
          htmlCaption: payload['htmlCaption'] as String?,
          quotingStanzaId: payload['quotingStanzaId'] as String?,
          quotedMessageId: payload['quotedMessageId'] as int?,
          replyToRfc724Mid: payload['replyToRfc724Mid'] as String?,
          allowAutomaticThreading: payload['allowAutomaticThreading'] as bool,
          accountId: payload['accountId'] as int?,
          authorizeSubmission: _submissionAuthorizer(payload),
          forcePlaintext: payload['forcePlaintext'] as bool,
          skipAutocrypt: payload['skipAutocrypt'] as bool,
        );
      case 'ensureChatForAddress':
        return _transport.ensureChatForAddress(
          address: payload['address'] as String,
          displayName: payload['displayName'] as String?,
          accountId: payload['accountId'] as int?,
        );
      case 'createContact':
        return _transport.createContact(
          address: payload['address'] as String,
          displayName: payload['displayName'] as String?,
          accountId: payload['accountId'] as int?,
        );
      case 'blockContact':
        return _transport.blockContact(
          payload['address'] as String,
          accountId: payload['accountId'] as int?,
        );
      case 'unblockContact':
        return _transport.unblockContact(
          payload['address'] as String,
          accountId: payload['accountId'] as int?,
        );
      case 'markNoticedChat':
        return _transport.markNoticedChat(
          payload['chatId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'markSeenMessages':
        return _transport.markSeenMessages(
          (payload['messageIds'] as List).cast<int>(),
          accountId: payload['accountId'] as int?,
        );
      case 'getFreshMessageCountSafe':
        return _transport.getFreshMessageCountSafe(
          payload['chatId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'getChatlist':
        return _transport.getChatlist(
          flags: payload['flags'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'getChat':
        return _transport.getChat(
          payload['chatId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'getUnreadMessageIdsByChat':
        return _transport.getUnreadMessageIdsByChat(
          accountId: payload['accountId'] as int,
          chatId: payload['chatId'] as int?,
          senderAddress: payload['senderAddress'] as String?,
        );
      case 'getFreshMessageIds':
        return _transport.getFreshMessageIds(
          accountId: payload['accountId'] as int?,
        );
      case 'fetchMailboxHistory':
        return _transport.fetchMailboxHistory(
          accountId: payload['accountId'] as int,
          request: (payload['request'] as Map).cast<String, Object?>(),
        );
      case 'fetchInboxHistoryPage':
        return _transport.fetchInboxHistoryPage(
          accountId: payload['accountId'] as int,
          limit: payload['limit'] as int,
        );
      case 'maxMessageId':
        return _transport.maxMessageId(accountId: payload['accountId'] as int?);
      case 'messageIdsAfter':
        return _transport.messageIdsAfter(
          afterId: payload['afterId'] as int,
          limit: payload['limit'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'canDeleteMessages':
        return _transport.canDeleteMessages(
          (payload['messageIds'] as List).cast<int>(),
          accountId: payload['accountId'] as int,
        );
      case 'deleteMessages':
        return _transport.deleteMessages(
          (payload['messageIds'] as List).cast<int>(),
          accountId: payload['accountId'] as int?,
        );
      case 'getChatMessageIds':
        return _transport.getChatMessageIds(
          chatId: payload['chatId'] as int,
          beforeMessageId: payload['beforeMessageId'] as int?,
          accountId: payload['accountId'] as int?,
        );
      case 'hydrateMessages':
        await _transport.hydrateMessages(
          (payload['messageIds'] as List).cast<int>(),
          accountId: payload['accountId'] as int?,
        );
        return null;
      case 'setChatVisibility':
        return _transport.setChatVisibility(
          chatId: payload['chatId'] as int,
          visibility: payload['visibility'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'downloadFullMessage':
        return _transport.downloadFullMessage(
          payload['messageId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'resendMessages':
        return _transport.resendMessages(
          (payload['messageIds'] as List).cast<int>(),
          accountId: payload['accountId'] as int?,
          authorizeSubmission: _submissionAuthorizer(payload),
        );
      case 'sendTextWithQuote':
        return _transport.sendTextWithQuote(
          chatId: payload['chatId'] as int,
          body: payload['body'] as String,
          quotedMessageId: payload['quotedMessageId'] as int,
          quotedStanzaId: payload['quotedStanzaId'] as String?,
          subject: payload['subject'] as String?,
          htmlBody: payload['htmlBody'] as String?,
          accountId: payload['accountId'] as int?,
          forcePlaintext: payload['forcePlaintext'] as bool,
          skipAutocrypt: payload['skipAutocrypt'] as bool,
        );
      case 'getQuotedMessage':
        return _transport.getQuotedMessage(
          payload['messageId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'getReplyParentId':
        return _transport.getReplyParentId(
          payload['messageId'] as int,
          accountId: payload['accountId'] as int,
        );
      case 'setDraft':
        return _transport.setDraft(
          chatId: payload['chatId'] as int,
          message: payload['message'] as DeltaMessage?,
          accountId: payload['accountId'] as int?,
        );
      case 'getDraft':
        return _transport.getDraft(
          payload['chatId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'getMessage':
        return _transport.getMessage(
          payload['messageId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'getMessageStatus':
        return _transport.getMessageStatus(
          payload['messageId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'getMessages':
        return _transport.getMessages(
          (payload['messageIds'] as List).cast<int>(),
          accountId: payload['accountId'] as int?,
        );
      case 'getMessageStatuses':
        return _transport.getMessageStatuses(
          (payload['messageIds'] as List).cast<int>(),
          accountId: payload['accountId'] as int?,
        );
      case 'getMessageMimeHeaders':
        return _transport.getMessageMimeHeaders(
          payload['messageId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'getMessageOriginalRecipients':
        return _transport.getMessageOriginalRecipients(
          payload['messageId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'getMessageReplyHeaders':
        return _transport.getMessageReplyHeaders(
          payload['messageId'] as int,
          accountId: payload['accountId'] as int,
        );
      case 'getMessageRfc724Mid':
        return _transport.getMessageRfc724Mid(
          payload['messageId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'getMessageIdsByRfc724Mid':
        return _transport.getMessageIdsByRfc724Mid(
          payload['messageId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'getProviderSpamState':
        return _transport.getProviderSpamState(
          payload['messageId'] as int,
          accountId: payload['accountId'] as int,
        );
      case 'queueProviderSpamMove':
        await _transport.queueProviderSpamMove(
          payload['messageId'] as int,
          accountId: payload['accountId'] as int,
          spam: payload['spam'] as bool,
        );
        return null;
      case 'getProviderSpamStates':
        return _transport.getProviderSpamStates(
          afterMessageId: payload['afterMessageId'] as int,
          limit: payload['limit'] as int,
          accountId: payload['accountId'] as int,
        );
      case 'getMessageInfo':
        return _transport.getMessageInfo(
          payload['messageId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'getMessageDebugInfo':
        return _transport.getMessageDebugInfo(
          payload['messageId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'getMessageFullHtml':
        return _transport.getMessageFullHtml(
          payload['messageId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'getMessageRfc822Body':
        return _transport.getMessageRfc822Body(
          payload['messageId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'getContactIds':
        return _transport.getContactIds(
          flags: payload['flags'] as int,
          query: payload['query'] as String?,
          accountId: payload['accountId'] as int?,
        );
      case 'getBlockedContactIds':
        return _transport.getBlockedContactIds(
          accountId: payload['accountId'] as int?,
        );
      case 'deleteContact':
        return _transport.deleteContact(
          payload['contactId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'getContact':
        return _transport.getContact(
          payload['contactId'] as int,
          accountId: payload['accountId'] as int?,
        );
      case 'deleteStorageArtifacts':
        await _transport.deleteStorageArtifacts(
          databasePrefix: payload['databasePrefix'] as String?,
        );
        return null;
      default:
        throw EmailDeltaWorkerRuntimeException('Unknown Delta worker op $op.');
    }
  }

  Iterable<int> _singleAccountId(int? accountId) sync* {
    if (accountId != null) {
      yield accountId;
    }
  }

  Map<String, Object?> _runtimeState({
    Iterable<int> accountIds = const <int>[],
  }) {
    final ids = <int>{...accountIds};
    final primaryAccountId = _transport.primaryAccountId;
    if (primaryAccountId != null) {
      ids.add(primaryAccountId);
    }
    final selfJids = <int, String>{};
    for (final id in ids) {
      final jid = _transport.selfJidForAccount(id);
      if (jid != null && jid.isNotEmpty) {
        selfJids[id] = jid;
      }
    }
    return {
      'accountsSupported': _transport.accountsSupported,
      'accountsActive': _transport.accountsActive,
      'primaryAccountId': primaryAccountId,
      'isIoRunning': _transport.isIoRunning,
      'selfJids': selfJids.map(
        (accountId, jid) => MapEntry(accountId.toString(), jid),
      ),
    };
  }
}
