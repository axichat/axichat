// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:equatable/equatable.dart';
import 'package:delta_ffi/delta_safe.dart';

enum DeltaChatErrorCode {
  network,
  auth,
  server,
  attachmentTooLarge,
  permission,
  internal,
}

sealed class DeltaChatException extends Equatable implements Exception {
  const DeltaChatException({
    required this.code,
    required this.operation,
    required this.message,
  });

  final DeltaChatErrorCode code;
  final String operation;
  final String message;

  @override
  List<Object?> get props => [code, operation, message];

  @override
  String toString() => 'DeltaChatException($code, $operation): $message';
}

class DeltaNetworkException extends DeltaChatException {
  const DeltaNetworkException({
    required super.operation,
    required super.message,
  }) : super(code: DeltaChatErrorCode.network);
}

class DeltaAuthException extends DeltaChatException {
  const DeltaAuthException({
    required super.operation,
    required super.message,
    required this.evidence,
  }) : super(code: DeltaChatErrorCode.auth);

  final DeltaAuthenticationEvidence evidence;
}

class DeltaServerException extends DeltaChatException {
  const DeltaServerException({required super.operation, required super.message})
    : super(code: DeltaChatErrorCode.server);
}

class DeltaAttachmentTooLargeException extends DeltaChatException {
  const DeltaAttachmentTooLargeException({
    required super.operation,
    required super.message,
  }) : super(code: DeltaChatErrorCode.attachmentTooLarge);
}

class DeltaPermissionException extends DeltaChatException {
  const DeltaPermissionException({
    required super.operation,
    required super.message,
  }) : super(code: DeltaChatErrorCode.permission);
}

class DeltaInternalException extends DeltaChatException {
  const DeltaInternalException({
    required super.operation,
    required super.message,
  }) : super(code: DeltaChatErrorCode.internal);
}

class DeltaChatExceptionMapper {
  const DeltaChatExceptionMapper._();

  static DeltaChatException fromDeltaSafe(
    DeltaSafeException error, {
    required String operation,
    String? fallbackMessage,
  }) {
    final evidence = error is DeltaOperationException
        ? error.authenticationEvidence
        : null;
    if (evidence != null &&
        evidence.outcome == DeltaAuthenticationOutcome.rejected) {
      return DeltaAuthException(
        operation: operation,
        message: error.message,
        evidence: evidence,
      );
    }
    return fromCoreMessage(
      operation: operation,
      message: error.message,
      fallbackMessage: fallbackMessage,
    );
  }

  static DeltaChatException fromCoreMessage({
    required String operation,
    String? message,
    String? fallbackMessage,
  }) {
    final normalized = (message ?? '').trim();
    final resolvedMessage = normalized.isEmpty
        ? (fallbackMessage ?? '')
        : normalized;
    final lower = resolvedMessage.toLowerCase();
    if (_matchesAny(lower, const ['network', 'disconnect', 'offline', 'dns'])) {
      return DeltaNetworkException(
        operation: operation,
        message: resolvedMessage,
      );
    }
    if (isAttachmentTooLarge(lower)) {
      return DeltaAttachmentTooLargeException(
        operation: operation,
        message: resolvedMessage,
      );
    }
    if (_matchesAny(lower, const ['permission', 'not allowed', 'forbidden'])) {
      return DeltaPermissionException(
        operation: operation,
        message: resolvedMessage,
      );
    }
    if (_matchesAny(lower, const [
      'server',
      'imap',
      'smtp',
      'timeout',
      'remote',
    ])) {
      return DeltaServerException(
        operation: operation,
        message: resolvedMessage,
      );
    }
    return DeltaInternalException(
      operation: operation,
      message: resolvedMessage,
    );
  }

  static bool isAttachmentTooLarge(String lowerCaseMessage) =>
      _matchesAny(lowerCaseMessage, const [
        'too large',
        'message size exceeds',
        'maximum message size',
        '5.3.4',
      ]);

  static bool isAuthenticationFailure(String message) {
    final lower = message.toLowerCase();
    return _matchesAny(lower, const [
          'authentication failed',
          'authenticationfailed',
          'invalid credentials',
          'login failed',
          '535 ',
        ]) ||
        RegExp(r'\b5\.7\.8\b').hasMatch(lower);
  }

  static bool _matchesAny(String input, List<String> needles) =>
      needles.any(input.contains);
}

final class EmailDeltaWorkerRuntimeException implements Exception {
  const EmailDeltaWorkerRuntimeException(this.message);

  final String message;

  @override
  String toString() => 'EmailDeltaWorkerRuntimeException: $message';
}
