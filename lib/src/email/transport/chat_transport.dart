// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/email/models/email_attachment.dart';
import 'package:delta_ffi/delta_safe.dart' show DeltaCoreEvent;

/// Contract that allows the application to plug different transports
/// (Delta Chat, SMTP, etc.) behind the existing chat/domain layer.
abstract class ChatTransport {
  /// Prepares any persistent state (databases, caches, etc.).
  Future<void> ensureInitialized({
    required String databasePrefix,
    required String databasePassphrase,
  });

  /// Configures account credentials inside the transport.
  Future<void> configureAccount({
    required String address,
    required String password,
    Map<String, String> additional = const {},
  });

  /// Opens connections / event streams.
  Future<void> start();

  /// Stops IO without disposing the underlying resources.
  Future<void> stop();

  /// Tears down all resources.
  Future<void> dispose();

  /// Sends a plaintext message to an existing chat id.
  Future<int> sendText({
    required int chatId,
    required String body,
    String? subject,
    String? shareId,
    String? localBodyOverride,
    String? htmlBody,
    String? replyToRfc724Mid,
    bool forcePlaintext = false,
    bool skipAutocrypt = false,
  });

  /// Sends an attachment message to an existing chat id.
  Future<int> sendAttachment({
    required int chatId,
    required EmailAttachment attachment,
    String? subject,
    String? shareId,
    String? captionOverride,
    String? htmlCaption,
    String? replyToRfc724Mid,
    bool forcePlaintext = false,
    bool skipAutocrypt = false,
  });

  /// Ensures there is a 1:1 chat for the provided address and returns
  /// its Delta Chat chat_id.
  Future<int> ensureChatForAddress({
    required String address,
    String? displayName,
    int? accountId,
  });

  /// Saves an address in the underlying transport contacts store without
  /// creating a chat thread.
  Future<int> createContact({
    required String address,
    String? displayName,
    int? accountId,
  });

  /// Returns the coarse connectivity state defined by Delta Chat core.
  Future<int?> connectivity({int? accountId});

  /// Stream of raw core events emitted by the transport.
  Stream<DeltaCoreEvent> get events;
}
