// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/email/models/email_attachment.dart';
import 'package:axichat/src/email/models/email_submission_result.dart';
import 'package:delta_ffi/delta_safe.dart' show DeltaCoreEvent;

abstract class ChatTransport {
  Future<void> ensureInitialized({
    required String databasePrefix,
    required String databasePassphrase,
  });

  Future<void> configureAccount({
    required String address,
    required String password,
    Map<String, String> additional = const {},
  });

  Future<void> start();

  Future<void> stop();

  Future<void> dispose();

  Future<EmailSubmissionResult> sendText({
    required int chatId,
    required String body,
    String? subject,
    String? shareId,
    String? localBodyOverride,
    String? htmlBody,
    String? replyToRfc724Mid,
    bool allowAutomaticThreading = true,
    bool forcePlaintext = false,
    bool skipAutocrypt = false,
  });

  Future<EmailSubmissionResult> sendAttachment({
    required int chatId,
    required EmailAttachment attachment,
    String? subject,
    String? shareId,
    String? captionOverride,
    String? htmlCaption,
    String? replyToRfc724Mid,
    bool allowAutomaticThreading = true,
    bool forcePlaintext = false,
    bool skipAutocrypt = false,
  });

  Future<int> ensureChatForAddress({
    required String address,
    String? displayName,
    int? accountId,
  });

  Future<int> createContact({
    required String address,
    String? displayName,
    int? accountId,
  });

  Future<int?> connectivity({int? accountId});

  Stream<DeltaCoreEvent> get events;
}
