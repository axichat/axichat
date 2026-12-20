// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'package:axichat/src/hosted_account/hosted_account_service.dart';
import 'package:axichat/src/common/hosted_endpoint_config.dart';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show min;
import 'dart:ui';

import 'package:archive/archive_io.dart';
import 'package:async/async.dart';
import 'package:stream_transform/stream_transform.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/common/anti_abuse_sync.dart';
import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/foreground_task_messages.dart';
import 'package:axichat/src/common/startup/android_messaging_runtime.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/common/synthetic_forward.dart';
import 'package:axichat/src/common/synthetic_reply.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/unicode_safety.dart';
import 'package:axichat/src/demo/demo_chats.dart';
import 'package:axichat/src/demo/demo_mode.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:delta_ffi/delta_safe.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/isolate.dart' show DriftRemoteException;
import 'package:uuid/uuid.dart';
import 'package:sqlite3/common.dart' show SqliteException;

import 'package:axichat/src/email/models/email_provider.dart';
import 'package:axichat/src/email/models/email_account.dart';
import 'package:axichat/src/email/models/email_attachment.dart';
import 'package:axichat/src/email/models/email_submission_result.dart';
import 'package:axichat/src/email/models/email_imap_capabilities.dart';
import 'package:axichat/src/email/models/fan_out_recipient_state.dart';
import 'package:axichat/src/email/models/fan_out_recipient_status.dart';
import 'package:axichat/src/email/models/fan_out_send_report.dart';
import 'package:axichat/src/email/models/share_context.dart';
import 'package:axichat/src/email/service/delta_chat_exception.dart';
import 'package:axichat/src/email/service/email_blocking_service.dart';
import 'package:axichat/src/email/sync/delta_event_consumer.dart';
import 'package:axichat/src/email/transport/email_delta_transport.dart';
import 'package:axichat/src/email/transport/email_delta_worker_runtime.dart';
import 'package:axichat/src/email/models/email_sync_state.dart';
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/common/history_import.dart';
import 'package:axichat/src/email/util/delta_jids.dart';
import 'package:axichat/src/email/util/email_header_safety.dart';
import 'package:axichat/src/email/service/share_token_codec.dart';
import 'package:axichat/src/email/util/email_link_media_metadata.dart';
import 'package:axichat/src/email/util/email_message_ids.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/notifications/notification_service.dart';
import 'package:axichat/src/notifications/notification_payload.dart';
import 'package:axichat/src/storage/credential_store.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/connection/foreground_socket.dart';

export 'package:axichat/src/email/models/email_submission_result.dart';

part 'package:axichat/src/email/service/mailbox_history.dart';

enum _EmailSyncSource {
  unknown,
  coreError,
  selfNotInGroup,
  connectivityConfirm,
  connectivityApply,
  connectivityChangedEvent,
  backgroundFetchDone,
  mailPushHint,
  networkAvailable,
  networkLost,
  reconnectRestart,
  channelOverflow,
  channelOverflowFailure,
  channelOverflowComplete,
  bootstrapStart,
  bootstrapRetry,
  bootstrapComplete,
  reconnectCatchUp,
  passwordRefreshPending,
}

enum _EmailCatchUpReason {
  mailPushHint,
  homeUnreadRefresh,
  homeHistoryRefresh,
  syncInboxAndSent,
  backgroundFetchDone,
  incomingMsgBunch,
  foregroundResume,
  channelOverflow,
  reconnectCatchUp,
}

enum _EmailCatchUpQueue { none, imapSync, channelOverflow, reconnectCatchUp }

enum _EmailCatchUpFetchDecision { none, skippedIoRunning, attempted }

enum _EmailCatchUpProjectDecision {
  none,
  skippedFetchFailed,
  requested,
  incremental,
  incrementalWithSnapshotFallback,
}

final class _EmailCatchUpResult {
  const _EmailCatchUpResult({
    required this.fetchDecision,
    required this.projectDecision,
    this.fetched = false,
    this.projected = false,
    this.projectedMessageCount = 0,
    this.projectedFreshIdCount = 0,
    this.projectedAffectedChatCount = 0,
    this.networkNotified = false,
  });

  final _EmailCatchUpFetchDecision fetchDecision;
  final _EmailCatchUpProjectDecision projectDecision;
  final bool fetched;
  final bool projected;
  final int projectedMessageCount;
  final int projectedFreshIdCount;
  final int projectedAffectedChatCount;
  final bool networkNotified;

  static const skipped = _EmailCatchUpResult(
    fetchDecision: _EmailCatchUpFetchDecision.none,
    projectDecision: _EmailCatchUpProjectDecision.none,
  );
}

final class _EmailFreshProjectionResult {
  const _EmailFreshProjectionResult({
    this.freshIdCount = 0,
    this.syncedMessageCount = 0,
    this.affectedChatCount = 0,
  });

  final int freshIdCount;
  final int syncedMessageCount;
  final int affectedChatCount;

  bool get hadFreshIds => freshIdCount > 0;

  bool get projectedLocalState =>
      syncedMessageCount > 0 || affectedChatCount > 0;
}

enum EmailChatNoticeSyncStatus { freshCleared, partial, unresolved, failed }

final class EmailChatNoticeSyncResult {
  const EmailChatNoticeSyncResult({
    required this.status,
    this.deltaAccountId,
    this.chatIds = const <int>[],
    this.noticeRequestCount = 0,
    this.noticeAcceptedCount = 0,
    this.coreNoticeRequested = false,
    this.coreNoticeAccepted = false,
  });

  final EmailChatNoticeSyncStatus status;
  final int? deltaAccountId;
  final List<int> chatIds;
  final int noticeRequestCount;
  final int noticeAcceptedCount;
  final bool coreNoticeRequested;
  final bool coreNoticeAccepted;

  bool get terminalSuccess => status == EmailChatNoticeSyncStatus.freshCleared;
}

enum EmailMessageSeenSyncStatus { sent, pending, unresolved, failed }

final class EmailMessageSeenSyncResult {
  const EmailMessageSeenSyncResult({
    required this.status,
    this.submittedCount = 0,
    this.verifiedSeenCount = 0,
    this.unresolvedCount = 0,
    this.transportAcceptedCount = 0,
  });

  final EmailMessageSeenSyncStatus status;
  final int submittedCount;
  final int verifiedSeenCount;
  final int unresolvedCount;
  final int transportAcceptedCount;

  bool get terminalSuccess => status == EmailMessageSeenSyncStatus.sent;
}

final class EmailContentJobKey {
  const EmailContentJobKey({
    required this.deltaAccountId,
    required this.deltaChatId,
    required this.deltaMsgId,
  });

  final int deltaAccountId;
  final int deltaChatId;
  final int deltaMsgId;

  @override
  bool operator ==(Object other) {
    return other is EmailContentJobKey &&
        other.deltaAccountId == deltaAccountId &&
        other.deltaChatId == deltaChatId &&
        other.deltaMsgId == deltaMsgId;
  }

  @override
  int get hashCode => Object.hash(deltaAccountId, deltaChatId, deltaMsgId);

  @override
  String toString() => '$deltaAccountId:$deltaChatId:$deltaMsgId';
}

enum EmailContentPreparationPriority { visible, manual }

final class EmailContentPreparationSnapshot {
  const EmailContentPreparationSnapshot({
    required this.activeBodyHydrationKeys,
    required this.activeHtmlDerivationKeys,
    Set<EmailContentJobKey>? activeLoadingIndicatorKeys,
    required this.revision,
  }) : activeLoadingIndicatorKeys =
           activeLoadingIndicatorKeys ?? activeBodyHydrationKeys;

  static const empty = EmailContentPreparationSnapshot(
    activeBodyHydrationKeys: <EmailContentJobKey>{},
    activeHtmlDerivationKeys: <EmailContentJobKey>{},
    activeLoadingIndicatorKeys: <EmailContentJobKey>{},
    revision: 0,
  );

  final Set<EmailContentJobKey> activeBodyHydrationKeys;
  final Set<EmailContentJobKey> activeHtmlDerivationKeys;
  final Set<EmailContentJobKey> activeLoadingIndicatorKeys;
  final int revision;
}

final class EmailOriginalContentSnapshot {
  const EmailOriginalContentSnapshot({
    required this.htmlByKey,
    required this.loadingKeys,
    required this.unavailableKeys,
    required this.revision,
  });

  static const empty = EmailOriginalContentSnapshot(
    htmlByKey: <EmailContentJobKey, String>{},
    loadingKeys: <EmailContentJobKey>{},
    unavailableKeys: <EmailContentJobKey>{},
    revision: 0,
  );

  final Map<EmailContentJobKey, String> htmlByKey;
  final Set<EmailContentJobKey> loadingKeys;
  final Set<EmailContentJobKey> unavailableKeys;
  final int revision;
}

final class _EmailContentBodyTask {
  _EmailContentBodyTask({
    required this.key,
    required this.message,
    required this.queuedAt,
    required this.generation,
  });

  final EmailContentJobKey key;
  Message message;
  final DateTime queuedAt;
  final int generation;
  bool started = false;
  bool loadingIndicatorVisible = false;
}

final class _EmailContentHtmlDerivationTask {
  _EmailContentHtmlDerivationTask({
    required this.source,
    required this.queuedAt,
    required this.generation,
  });

  final EmailHtmlSource source;
  String get digest => source.digest;
  final DateTime queuedAt;
  final int generation;
  final Map<EmailContentJobKey, Message> messagesByKey =
      <EmailContentJobKey, Message>{};
  bool started = false;
}

final class _EmailContentRetryDeferral {
  const _EmailContentRetryDeferral({
    required this.fingerprint,
    required this.failureCount,
    required this.nextRetryAt,
  });

  final String fingerprint;
  final int failureCount;
  final DateTime nextRetryAt;
}

final class EmailFullMessageHydrationResult {
  const EmailFullMessageHydrationResult({
    required this.accepted,
    required this.html,
    required this.settled,
    required this.timedOut,
    required this.bodyAvailable,
  });

  final bool accepted;
  final String? html;
  final bool settled;
  final bool timedOut;
  final bool bodyAvailable;
}

enum _EmailLinkMediaMetadataHydrationAction {
  syncFromMessageBody,
  preserveExisting,
  deferUntilHtmlDerivation,
}

extension _EmailSyncSourceLabels on _EmailSyncSource {
  String get logLabel => name;
}

enum _InitialInboxImport { attempted, waitingForForeground }

enum _EmailRuntimePhase { stopped, running, stopping, stopFailed, disposing }

enum _EmailReconnectRestartPolicy { offlineOnly, foregroundResume }

enum _EmailNetworkTransition { lost, available, foregroundResumeAvailable }

enum EmailShutdownMode { graceful, logout }

enum EmailPasswordRefreshResult {
  confirmed,
  reconnectPending;

  bool get isConfirmed => this == confirmed;
}

enum EmailOutgoingEncryptionMode {
  plaintextNoAutocrypt,
  autocryptBeta;

  bool get forcePlaintext => this == plaintextNoAutocrypt;

  bool get skipAutocrypt => this == plaintextNoAutocrypt;
}

final class EmailSendSuccess {
  const EmailSendSuccess({
    required this.recipientAddress,
    required this.senderAddress,
    required this.principalAddress,
  });

  final String recipientAddress;
  final String? senderAddress;
  final String principalAddress;
}

enum ProviderSpamMovePhase { queued, failed, confirmed }

final class ProviderSpamMoveUpdate {
  const ProviderSpamMoveUpdate({
    required this.message,
    required this.spam,
    required this.phase,
  });

  final Message message;
  final bool spam;
  final ProviderSpamMovePhase phase;
}

final class EmailEncryptionAccountInfo {
  const EmailEncryptionAccountInfo({
    required this.normalizedAddress,
    required this.deltaAccountId,
    this.hasSelfKey = false,
  });

  final String normalizedAddress;
  final int deltaAccountId;
  final bool hasSelfKey;
}

final class EmailEncryptionKeyExport {
  const EmailEncryptionKeyExport({
    required this.normalizedAddress,
    required this.archiveBytes,
  });

  final String normalizedAddress;
  final Uint8List archiveBytes;
}

enum EmailOpenPgpKeyKind { public, private }

enum EmailOpenPgpIdentityBinding { addressMatch, userConfirmed }

final class EmailOpenPgpKeyMetadata {
  const EmailOpenPgpKeyMetadata({
    required this.kind,
    required this.fingerprint,
    required this.userIds,
    required this.hasExpectedAddress,
    required this.hasEncryptionCapability,
  });

  final EmailOpenPgpKeyKind kind;
  final String fingerprint;
  final List<String> userIds;
  final bool hasExpectedAddress;
  final bool hasEncryptionCapability;

  bool get requiresIdentityConfirmation => !hasExpectedAddress;

  EmailOpenPgpIdentityBinding get defaultIdentityBinding => hasExpectedAddress
      ? EmailOpenPgpIdentityBinding.addressMatch
      : EmailOpenPgpIdentityBinding.userConfirmed;
}

final class EmailTrustedContactKey {
  const EmailTrustedContactKey({
    required this.deltaAccountId,
    required this.normalizedAddress,
    required this.fingerprint,
    required this.deltaContactId,
    required this.deltaChatId,
    required this.identityBinding,
    required this.userIds,
    required this.importedAt,
  });

  factory EmailTrustedContactKey.fromData(EmailTrustedContactKeyData data) {
    final decodedUserIds = switch (data.userIdsJson) {
      final String value when value.trim().isNotEmpty => jsonDecode(value),
      _ => const <Object?>[],
    };
    return EmailTrustedContactKey(
      deltaAccountId: data.deltaAccountId,
      normalizedAddress: data.address,
      fingerprint: data.fingerprint,
      deltaContactId: data.deltaContactId,
      deltaChatId: data.deltaChatId,
      identityBinding: _emailOpenPgpIdentityBindingFromStorage(
        data.identityBinding,
      ),
      userIds: switch (decodedUserIds) {
        final List<Object?> values =>
          values
              .map((value) => value?.toString() ?? '')
              .where((value) => value.trim().isNotEmpty)
              .toList(growable: false),
        _ => const <String>[],
      },
      importedAt: data.importedAt,
    );
  }

  final int deltaAccountId;
  final String normalizedAddress;
  final String fingerprint;
  final int deltaContactId;
  final int deltaChatId;
  final EmailOpenPgpIdentityBinding identityBinding;
  final List<String> userIds;
  final DateTime importedAt;

  EmailTrustedContactKeyData toData() => EmailTrustedContactKeyData(
    deltaAccountId: deltaAccountId,
    address: normalizedAddress,
    fingerprint: fingerprint,
    deltaContactId: deltaContactId,
    deltaChatId: deltaChatId,
    identityBinding: identityBinding.name,
    userIdsJson: jsonEncode(userIds),
    importedAt: importedAt,
  );
}

EmailOpenPgpIdentityBinding _emailOpenPgpIdentityBindingFromStorage(
  String value,
) {
  for (final binding in EmailOpenPgpIdentityBinding.values) {
    if (binding.name == value) {
      return binding;
    }
  }
  return EmailOpenPgpIdentityBinding.userConfirmed;
}

sealed class EmailEncryptionKeyException implements Exception {
  const EmailEncryptionKeyException();
}

final class EmailEncryptionNoActiveAccountException
    extends EmailEncryptionKeyException {
  const EmailEncryptionNoActiveAccountException();
}

final class EmailEncryptionUnsupportedKeyFormatException
    extends EmailEncryptionKeyException {
  const EmailEncryptionUnsupportedKeyFormatException();
}

final class EmailEncryptionNoPrivateKeyFoundException
    extends EmailEncryptionKeyException {
  const EmailEncryptionNoPrivateKeyFoundException();
}

final class EmailEncryptionAmbiguousKeyArchiveException
    extends EmailEncryptionKeyException {
  const EmailEncryptionAmbiguousKeyArchiveException();
}

final class EmailEncryptionImportFailedException
    extends EmailEncryptionKeyException {
  const EmailEncryptionImportFailedException();
}

final class EmailEncryptionExportFailedException
    extends EmailEncryptionKeyException {
  const EmailEncryptionExportFailedException();
}

final class EmailEncryptionSaveFailedException
    extends EmailEncryptionKeyException {
  const EmailEncryptionSaveFailedException();
}

sealed class EmailContactKeyException implements Exception {
  const EmailContactKeyException();
}

final class EmailContactKeyNoActiveAccountException
    extends EmailContactKeyException {
  const EmailContactKeyNoActiveAccountException();
}

final class EmailContactKeyUnsupportedFormatException
    extends EmailContactKeyException {
  const EmailContactKeyUnsupportedFormatException();
}

final class EmailContactKeyImportFailedException
    extends EmailContactKeyException {
  const EmailContactKeyImportFailedException();
}

final class EmailContactKeyRemoveFailedException
    extends EmailContactKeyException {
  const EmailContactKeyRemoveFailedException();
}

final class EmailConnectionConfigBuilder {
  const EmailConnectionConfigBuilder(this._builder);

  final Map<String, String> Function(String address, EndpointConfig config)
  _builder;

  Map<String, String> call(String address, EndpointConfig config) =>
      _builder(address, config);
}

final class _EmailSetupRequest {
  const _EmailSetupRequest({
    required this.jid,
    required this.databasePrefix,
    required this.databasePassphrase,
    required this.passwordOverride,
    required this.persistCredentials,
    this.addressOverride,
  });

  final String jid;
  final String databasePrefix;
  final String databasePassphrase;
  final String? passwordOverride;
  final String? addressOverride;
  final bool persistCredentials;
}

final class _EmailAccountBinding {
  const _EmailAccountBinding({
    required this.address,
    required this.deltaAccountId,
  });

  final String address;
  final int deltaAccountId;

  String get senderJid => address;
}

final class _EmailChatBinding {
  const _EmailChatBinding({
    required this.chat,
    required this.deltaChatId,
    required this.account,
  });

  final Chat chat;
  final int deltaChatId;
  final _EmailAccountBinding account;

  int get deltaAccountId => account.deltaAccountId;

  String get accountAddress => account.address;

  String get senderJid => account.senderJid;
}

final class EmailSubmissionSession {
  const EmailSubmissionSession._({
    required this.principal,
    required this.generation,
    required this.epoch,
    required this.transport,
    String? senderAddress,
    int? senderAccountId,
    HostedSendingGrant? grant,
  }) : _senderAddress = senderAddress,
       _senderAccountId = senderAccountId,
       _grant = grant;

  final String? principal;
  final int generation;
  final int? epoch;
  final EmailDeltaRuntime transport;
  final String? _senderAddress;
  final int? _senderAccountId;
  final HostedSendingGrant? _grant;
}

final class _EmailSubmissionRecord {
  const _EmailSubmissionRecord({
    required this.generation,
    required this.accountId,
    required this.messageId,
    required this.chatId,
    required this.localChatId,
    this.shareId,
    this.quotingStanzaId,
    this.assignOriginator = false,
    this.forwarded = false,
    this.forwardedFromJid,
    this.forwardedOriginalSenderLabel,
  });

  final int generation;
  final int accountId;
  final int messageId;
  final int chatId;
  final String localChatId;
  final String? shareId;
  final String? quotingStanzaId;
  final bool assignOriginator;
  final bool forwarded;
  final String? forwardedFromJid;
  final String? forwardedOriginalSenderLabel;

  (int, int) get key => (accountId, messageId);
}

final class _DeltaChatMessageId {
  const _DeltaChatMessageId({
    required this.accountId,
    required this.chatId,
    required this.msgId,
  });

  final int accountId;
  final int chatId;
  final int msgId;
}

final class _EmailRuntimeEventCore implements DeltaEventCore {
  const _EmailRuntimeEventCore({
    required EmailDeltaRuntime transport,
    required int accountId,
  }) : _transport = transport,
       _accountId = accountId;

  final EmailDeltaRuntime _transport;
  final int _accountId;

  @override
  int get accountId => _accountId;

  @override
  bool get supportsMessageRfc724Mid => true;

  @override
  bool get supportsMessageInfo => true;

  @override
  bool get supportsMessageDebugInfo => true;

  @override
  Future<List<DeltaChatlistEntry>> getChatlist({int flags = 0}) =>
      _transport.getChatlist(flags: flags, accountId: _accountId);

  @override
  Future<List<int>> getChatMessageIds({
    required int chatId,
    int? beforeMessageId,
  }) => _transport.getChatMessageIds(
    chatId: chatId,
    beforeMessageId: beforeMessageId,
    accountId: _accountId,
  );

  @override
  Future<DeltaMessage?> getMessage(int messageId) =>
      _transport.getMessage(messageId, accountId: _accountId);

  @override
  Future<DeltaMessageStatus?> getMessageStatus(int messageId) =>
      _transport.getMessageStatus(messageId, accountId: _accountId);

  @override
  Future<List<DeltaMessage>> getMessages(List<int> messageIds) =>
      _transport.getMessages(messageIds, accountId: _accountId);

  @override
  Future<List<DeltaMessageStatus>> getMessageStatuses(List<int> messageIds) =>
      _transport.getMessageStatuses(messageIds, accountId: _accountId);

  @override
  Future<Map<int, List<int>>> getUnreadMessageIdsByChat() =>
      _transport.getUnreadMessageIdsByChat(accountId: _accountId);

  @override
  Future<List<int>> getFreshMessageIds() =>
      _transport.getFreshMessageIds(accountId: _accountId);

  @override
  Future<DeltaFreshMessageCount> getFreshMessageCountSafe(int chatId) =>
      _transport.getFreshMessageCountSafe(chatId, accountId: _accountId);

  @override
  Future<bool> downloadFullMessage(int messageId) =>
      _transport.downloadFullMessage(messageId, accountId: _accountId);

  @override
  Future<String?> getMessageRfc724Mid(int messageId) =>
      _transport.getMessageRfc724Mid(messageId, accountId: _accountId);

  @override
  Future<List<int>> getMessageIdsByRfc724Mid(int messageId) =>
      _transport.getMessageIdsByRfc724Mid(messageId, accountId: _accountId);

  @override
  Future<Map<String, Object?>> getProviderSpamState(int messageId) =>
      _transport.getProviderSpamState(messageId, accountId: _accountId);

  @override
  Future<List<Map<String, Object?>>> getProviderSpamStates({
    required int afterMessageId,
    required int limit,
  }) => _transport.getProviderSpamStates(
    afterMessageId: afterMessageId,
    limit: limit,
    accountId: _accountId,
  );

  @override
  Future<String?> getMessageInfo(int messageId) =>
      _transport.getMessageInfo(messageId, accountId: _accountId);

  @override
  Future<String?> getMessageMimeHeaders(int messageId) =>
      _transport.getMessageMimeHeaders(messageId, accountId: _accountId);

  @override
  Future<DeltaOriginalRecipients?> getMessageOriginalRecipients(
    int messageId,
  ) =>
      _transport.getMessageOriginalRecipients(messageId, accountId: _accountId);

  @override
  Future<String?> getMessageDebugInfo(int messageId) =>
      _transport.getMessageDebugInfo(messageId, accountId: _accountId);

  @override
  Future<DeltaMessageRfc822Body?> getMessageRfc822Body(int messageId) =>
      _transport.getMessageRfc822Body(messageId, accountId: _accountId);

  @override
  Future<int?> getReplyParentId(int messageId) async {
    try {
      return await _transport.getReplyParentId(
        messageId,
        accountId: _accountId,
      );
    } on EmailDeltaWorkerRuntimeException catch (error) {
      throw DeltaOperationException(error.message);
    }
  }

  @override
  Future<DeltaContactPublicKeyImport> importContactPublicKey({
    required String address,
    required String displayName,
    required String armoredPublicKey,
  }) => _transport.importContactPublicKey(
    address: address,
    displayName: displayName,
    armoredPublicKey: armoredPublicKey,
    accountId: _accountId,
  );

  @override
  Future<DeltaChatSendCapabilities> chatSendCapabilities(int chatId) =>
      _transport.chatSendCapabilities(chatId: chatId, accountId: _accountId);

  @override
  Future<DeltaChat?> getChat(int chatId) =>
      _transport.getChat(chatId, accountId: _accountId);
}

final class _ExternalEmailAccountOperation {
  _ExternalEmailAccountOperation(this.timeout);
  final Duration timeout;
  final elapsed = Stopwatch()..start();
  Future<void>? configuration;
  void check() {
    if (elapsed.elapsed >= timeout) throw ExternalEmailAccountFailure.timeout;
  }
}

sealed class EmailProvisioningException implements Exception {
  const EmailProvisioningException({
    this.isRecoverable = false,
    this.shouldWipeCredentials = false,
  });

  final bool isRecoverable;
  final bool shouldWipeCredentials;

  @override
  String toString() => runtimeType.toString();
}

final class EmailProvisioningMissingAddressException
    extends EmailProvisioningException {
  const EmailProvisioningMissingAddressException();
}

final class EmailProvisioningMissingPasswordException
    extends EmailProvisioningException {
  const EmailProvisioningMissingPasswordException();
}

final class EmailProvisioningAccountUnavailableException
    extends EmailProvisioningException {
  const EmailProvisioningAccountUnavailableException();
}

final class EmailProvisioningInitializationException
    extends EmailProvisioningException {
  const EmailProvisioningInitializationException() : super(isRecoverable: true);
}

final class EmailProvisioningTimeoutException
    extends EmailProvisioningException {
  const EmailProvisioningTimeoutException() : super(isRecoverable: true);
}

final class EmailProvisioningNetworkUnavailableException
    extends EmailProvisioningException {
  const EmailProvisioningNetworkUnavailableException()
    : super(isRecoverable: true);
}

final class EmailProvisioningAuthenticationFailedException
    extends EmailProvisioningException {
  const EmailProvisioningAuthenticationFailedException()
    : super(shouldWipeCredentials: true);
}

final class EmailProvisioningConfigurationException
    extends EmailProvisioningException {
  const EmailProvisioningConfigurationException();
}

sealed class EmailServiceException implements Exception {
  const EmailServiceException();

  @override
  String toString() => runtimeType.toString();
}

final class EmailServiceMissingAddressException extends EmailServiceException {
  const EmailServiceMissingAddressException();
}

final class EmailServiceContactSaveException extends EmailServiceException {
  const EmailServiceContactSaveException();
}

final class EmailServiceSubjectTooLongException extends EmailServiceException {
  const EmailServiceSubjectTooLongException();
}

final class EmailServiceStoppingException extends EmailServiceException {
  const EmailServiceStoppingException();
}

final class EmailServiceChatPersistTimeoutException
    extends EmailServiceException {
  const EmailServiceChatPersistTimeoutException();
}

final class EmailServiceCoreBlockStateException extends EmailServiceException {
  const EmailServiceCoreBlockStateException();
}

enum EmailCoreBlockStateResult { applied, deferred, superseded }

final class EmailServiceMissingRecipientMetadataException
    extends EmailServiceException {
  const EmailServiceMissingRecipientMetadataException();
}

final class EmailServiceTrustedContactKeyUnavailableException
    extends EmailServiceException {
  const EmailServiceTrustedContactKeyUnavailableException();
}

final class EmailServiceExternalSendingUnavailableException
    extends EmailServiceException {
  const EmailServiceExternalSendingUnavailableException();
}

final class EmailServiceCrossAccountReplyUnavailableException
    extends EmailServiceException {
  const EmailServiceCrossAccountReplyUnavailableException();
}

final class EmailServiceExistingHistoryImportUnsupportedException
    extends EmailServiceException {
  const EmailServiceExistingHistoryImportUnsupportedException();
}

final class EmailServiceExistingHistoryImportFetchFailedException
    extends EmailServiceException {
  const EmailServiceExistingHistoryImportFetchFailedException();
}

sealed class FanOutValidationException implements Exception {
  const FanOutValidationException();

  int? get maxRecipients => null;

  String message(AppLocalizations l10n) => switch (this) {
    FanOutNoRecipientsException() => l10n.fanOutErrorNoRecipients,
    FanOutResolveFailedException() => l10n.fanOutErrorResolveFailed,
    FanOutTooManyRecipientsException(:final maxRecipients) =>
      l10n.fanOutErrorTooManyRecipients(maxRecipients),
    FanOutEmptyMessageException() => l10n.fanOutErrorEmptyMessage,
  };

  @override
  String toString() => runtimeType.toString();
}

final class FanOutNoRecipientsException extends FanOutValidationException {
  const FanOutNoRecipientsException();
}

final class FanOutResolveFailedException extends FanOutValidationException {
  const FanOutResolveFailedException();
}

final class FanOutTooManyRecipientsException extends FanOutValidationException {
  const FanOutTooManyRecipientsException(this._maxRecipients);

  final int _maxRecipients;

  @override
  int get maxRecipients => _maxRecipients;
}

final class FanOutEmptyMessageException extends FanOutValidationException {
  const FanOutEmptyMessageException();
}

final class _ResolvedFanOutTarget {
  const _ResolvedFanOutTarget({required this.intent, required this.chat});

  final EmailRecipientIntent intent;
  final Chat? chat;

  FanOutRecipientTargetSnapshot get requestedTarget =>
      FanOutRecipientTargetSnapshot.fromIntent(intent);
}

final class EmailAuthenticationFailure {
  const EmailAuthenticationFailure({
    required this.accountJid,
    required this.generation,
    required this.evidence,
  });
  final String accountJid;
  final int generation;
  final DeltaAuthenticationEvidence evidence;
}

class EmailService {
  static const int _defaultPageSize = 50;
  static const int _fanOutConcurrentOps = 4;
  static const int _contactHydrationConcurrentOps = 6;
  static const int _attachmentFanOutWarningBytes = 8 * 1024 * 1024;
  static const int _deltaMessageIdUnset = DeltaMessageId.none;
  static const int _emptyUnreadCount = 0;
  static const Duration _foregroundFetchTimeout = Duration(seconds: 15);
  static const Duration _connectivityProbeTimeout = Duration(seconds: 1);
  static const Duration _notificationFlushDelay = Duration(milliseconds: 500);
  static const Duration _contactsSyncDebounce = Duration(seconds: 2);
  static const int _connectivityConnectedMin = 4000;
  static const int _connectivityWorkingMin = 3000;
  static const int _connectivityConnectingMin = 2000;
  static const int _connectivityLogIntervalSeconds = 5;
  static const Duration _connectivityLogInterval = Duration(
    seconds: _connectivityLogIntervalSeconds,
  );
  static const Duration _connectivityHealthyReadReuseWindow = Duration(
    seconds: 1,
  );
  static const Duration _chatlistRefreshRecentSuppressionWindow = Duration(
    milliseconds: 500,
  );
  static const String _emailConnectivityLogPrefix = 'Email connectivity';
  static const String _emailSyncLogPrefix = 'Email sync state';
  static const String _emailLogSourceLabel = 'source';
  static const String _emailLogValueLabel = 'value';
  static const String _emailLogStateLabel = 'state';
  static const String _emailLogConnectivityLabel = 'connectivity';
  static const String _emailLogHasMessageLabel = 'hasMessage';
  static const String _emailLogUnknownValue = 'unknown';
  static const int _connectivityDowngradeGraceSeconds = 2;
  static const Duration _connectivityDowngradeGrace = Duration(
    seconds: _connectivityDowngradeGraceSeconds,
  );
  static const int _coreDraftMessageId = 0;
  static const int _deltaEventMessageUnset = 0;
  static const String _securityModeSsl = '1';
  static const String _securityModeStartTls = '2';
  static const String _unknownEmailPassword = '';
  static const String _emailBootstrapKeyPrefix = 'email_bootstrap_v1';
  static const String _connectionOverrideKeyPrefix =
      'email_connection_overrides_v1';
  static const String _credentialTrueValue = 'true';
  static const String _credentialFalseValue = 'false';
  static const String _connectionOverrideClearedValue = '';
  static const String _showEmailsConfigKey = 'show_emails';
  static const String _showEmailsAllValue = '2';
  static const String _senderDisplayNameConfigKey =
      EmailDeltaRuntime.senderDisplayNameConfigKey;
  static const String _systemConfigKeysConfigKey = 'sys.config_keys';
  static const String _downloadLimitConfigKey = 'download_limit';
  static const int _downloadLimitBytes = 163840;
  static const String _fetchExistingMsgsConfigKey = 'fetch_existing_msgs';
  static const String _fetchExistingMsgsDisabledValue = '0';
  static const int _existingHistoryImportDeltaIdPageSize = 500;
  static const int _existingHistoryImportProjectionBatchSize = 15;
  static const Duration _existingHistoryImportProjectionYieldDelay = Duration(
    milliseconds: 16,
  );
  static const int _existingHistoryImportProjectionStartDeltaMsgId = 0;
  static const String _existingHistoryImportJournalStatusImporting =
      'importing';
  static const String _emailHistoryImportPromptStatusAttemptFinished =
      'attempt_finished';
  static const String _emailHistoryImportPromptStatusCompleted = 'completed';
  static const String _mdnsEnabledConfigKey = 'mdns_enabled';
  static const String _mdnsEnabledValue = '1';
  static const String _mdnsDisabledValue = '0';
  static const String _signUnencryptedConfigKey = 'sign_unencrypted';
  static const String _signUnencryptedDisabledValue = '0';
  static const String _openPgpKeyIdConfigKey = 'key_id';
  static const String _privateKeyArmorBegin =
      '-----BEGIN PGP PRIVATE KEY BLOCK-----';
  static const String _publicKeyArmorBegin =
      '-----BEGIN PGP PUBLIC KEY BLOCK-----';
  static const String _emailEncryptionImportFileName = 'private-key.asc';
  static const String _emailEncryptionExportArchiveName =
      'axichat-email-openpgp-key.zip';
  static const Set<String> _emailEncryptionDirectImportExtensions = {
    '.asc',
    '.pgp',
    '.gpg',
  };
  static const String _syncMsgsConfigKey = 'sync_msgs';
  static const String _deltaAccountAddressConfigKey = 'addr';
  static const String _mailServerConfigKey = 'mail_server';
  static const String _mailPortConfigKey = 'mail_port';
  static const String _mailSecurityConfigKey = 'mail_security';
  static const String _mailUserConfigKey = 'mail_user';
  static const String _sendServerConfigKey = 'send_server';
  static const String _sendPortConfigKey = 'send_port';
  static const String _sendSecurityConfigKey = 'send_security';
  static const String _sendUserConfigKey = 'send_user';
  static const String _sendPasswordConfigKey = 'send_pw';
  static const int _portUnsetValue = 0;
  static const List<String> _connectionOverrideConfigKeys = <String>[
    _mailServerConfigKey,
    _mailPortConfigKey,
    _mailSecurityConfigKey,
    _mailUserConfigKey,
    _sendServerConfigKey,
    _sendPortConfigKey,
    _sendSecurityConfigKey,
    _sendUserConfigKey,
  ];
  static const List<EmailAttachment> _emptyEmailAttachments =
      <EmailAttachment>[];
  static const String _deltaContactIdPrefix = 'delta_contact_';
  static const int _deltaContactListFlags =
      DeltaContactListFlags.addSelf | DeltaContactListFlags.address;
  static const String _imapIdleConfigKey = 'imap_idle';
  static const String _imapIdleTimeoutConfigKey = 'imap_idle_timeout';
  static const String _imapMaxConnectionsConfigKey = 'imap_max_connections';
  static const Duration _imapIdleKeepaliveInterval = Duration(minutes: 25);
  static const Duration _imapSentPollIntervalSingleConnection = Duration(
    seconds: 60,
  );
  static const Duration _imapPollIntervalNoIdle = Duration(seconds: 30);
  static const Duration _imapSyncFetchTimeout = Duration(seconds: 25);
  static const Duration _imapCapabilityRefreshInterval = Duration(minutes: 10);
  static const Duration _pendingEmailBodyDownloadPollInterval = Duration(
    milliseconds: 250,
  );
  static const Duration _pendingEmailBodyDownloadTimeout = Duration(
    seconds: 30,
  );
  static const int _pendingEmailBodyDownloadConcurrentOps = 6;
  static const int _emailHtmlDerivationConcurrentOps = 1;
  static const Duration _emailHtmlDerivationTimeout = Duration(seconds: 30);
  static const Duration _emailContentRetrySecondDelay = Duration(minutes: 2);
  static const Duration _emailContentRetryMaxDelay = Duration(minutes: 5);
  static const Duration _reconnectRestartDelay = Duration(seconds: 2);
  static const int _imapConnectionLimitSingle = 1;
  static const int _imapConnectionLimitMulti = 2;
  static const Set<String> _imapConfigBoolTrueValues = {
    '1',
    'true',
    'yes',
    'on',
  };
  static const Set<String> _imapConfigBoolFalseValues = {
    '0',
    'false',
    'no',
    'off',
  };
  static const NotificationPayloadCodec _notificationPayloadCodec =
      NotificationPayloadCodec();

  static const String _deltaQueueOperationNameProcessDeltaEvent =
      'EmailService.processDeltaEvent';
  static const String _deltaQueueOperationNameFlushQueuedNotifications =
      'EmailService.flushQueuedNotifications';
  static const String _deltaQueueOperationNameSyncContactsFromCore =
      'EmailService.syncContactsFromCore';
  static const String _deltaQueueOperationNameRuntimeRestartRecovery =
      'EmailService.runtimeRestartRecovery';

  EmailService({
    required CredentialStore credentialStore,
    HostedAccountService? hostedAccountService,
    required Future<XmppDatabase> Function() databaseBuilder,
    EmailDeltaRuntime? transport,
    EmailDeltaRuntime Function()? transportFactory,
    EmailConnectionConfigBuilder? connectionConfigBuilder,
    NotificationService? notificationService,
    Logger? logger,
    ForegroundTaskBridge? foregroundBridge,
    EndpointConfig endpointConfig = const EndpointConfig(),
    bool emailReadReceiptsEnabled = false,
    Map<String, bool> emailEncryptionBetaEnabledByAddress =
        const <String, bool>{},
    this.onLinkedSenderAddressesChanged,
    String? Function()? xmppSelfJidProvider,
    Future<Chat?> Function(Chat?)? applyStoredChatSettings,
    Future<void> Function(String chatId, int operationEpoch)?
    acceptMessageRequestAfterSend,
    int Function()? xmppSessionEpochProvider,
    Future<void> Function({required String address, String? displayName})?
    saveManualContact,
    Stream<Object?>? mailPushHints,
    Duration accountConfigurationTimeout = const Duration(seconds: 60),
  }) : _credentialStore = credentialStore,
       _hostedAccountService = hostedAccountService,
       _accountConfigurationTimeout = accountConfigurationTimeout,
       _databaseBuilder = databaseBuilder,
       _endpointConfig = endpointConfig,
       _emailReadReceiptsEnabled = emailReadReceiptsEnabled,
       _emailEncryptionBetaEnabledByAddress = _normalizedEncryptionBetaMap(
         emailEncryptionBetaEnabledByAddress,
       ),
       _xmppSelfJidProvider = xmppSelfJidProvider,
       _applyStoredChatSettings = applyStoredChatSettings,
       _acceptMessageRequestAfterSend = acceptMessageRequestAfterSend,
       _xmppSessionEpochProvider = xmppSessionEpochProvider,
       _saveManualContact = saveManualContact,
       _connectionConfigBuilder =
           connectionConfigBuilder ??
           const EmailConnectionConfigBuilder(_defaultConnectionConfig),
       _log = logger ?? Logger('EmailService'),
       _notificationService = notificationService,
       _foregroundBridge = foregroundBridge ?? foregroundTaskBridge {
    _transportFactory =
        transportFactory ??
        () => EmailDeltaTransport(
          databaseBuilder: _databaseBuilder,
          databaseOperationTracker: _trackAppDatabaseOperation,
          logger: _log,
          xmppSelfJidProvider: _xmppSelfJidProvider,

          useAccounts: true,
        );
    _transport = transport ?? _transportFactory();
    _hostedAccountSubscription = hostedAccountService?.changes.listen((_) {
      _publishExternalAccounts();
    });
    _configureTransport(_transport);
    blocking = EmailBlockingService(
      databaseBuilder: databaseBuilder,
      onBlock: DeltaChatBlockCallback(
        (address) async =>
            await applyEmailBlocklistCoreState(
              address: address,
              blocked: true,
            ) ==
            EmailCoreBlockStateResult.applied,
      ),
      onUnblock: DeltaChatBlockCallback(
        (address) async =>
            await applyEmailBlocklistCoreState(
              address: address,
              blocked: false,
            ) ==
            EmailCoreBlockStateResult.applied,
      ),
    );
    _mailPushHintSubscription = mailPushHints?.listen((_) {
      fireAndForget(
        _handleMailPushHint,
        operationName: 'EmailService.mailPushHint',
      );
    });
    _registerForegroundEmailFetchListener();
    _attachTransportListener();
    _emailBlocklistCoreReadySubscription = readyTransitionStream
        .asyncMap((_) async {
          await _reconcileEmailBlocklistCoreState();
        })
        .listen((_) {});
    _providerSpamMoveReadySubscription = readyTransitionStream
        .asyncMap((_) => _observeProviderSpamMoves())
        .listen((_) {});
  }

  final CredentialStore _credentialStore;
  final Duration _accountConfigurationTimeout;
  final Future<XmppDatabase> Function() _databaseBuilder;
  late final EmailDeltaRuntime Function() _transportFactory;
  late EmailDeltaRuntime _transport;
  final EmailConnectionConfigBuilder _connectionConfigBuilder;
  final Logger _log;
  EndpointConfig _endpointConfig;
  bool _emailReadReceiptsEnabled;
  Map<String, bool> _emailEncryptionBetaEnabledByAddress;
  final void Function(
    String principal,
    MessageTransport transport,
    Set<String> addresses,
  )?
  onLinkedSenderAddressesChanged;
  final String? Function()? _xmppSelfJidProvider;
  final Future<Chat?> Function(Chat?)? _applyStoredChatSettings;
  final Future<void> Function(String chatId, int operationEpoch)?
  _acceptMessageRequestAfterSend;
  final int Function()? _xmppSessionEpochProvider;
  final Future<void> Function({required String address, String? displayName})?
  _saveManualContact;
  final NotificationService? _notificationService;
  final ForegroundTaskBridge? _foregroundBridge;
  StreamSubscription<Object?>? _mailPushHintSubscription;
  AppLocalizations? _localizations;
  final _EmailCredentialRuntimeSession _credentialSession =
      _EmailCredentialRuntimeSession();
  final _EmailNotificationQueueSession _notificationQueue =
      _EmailNotificationQueueSession();

  AppLocalizations get _l10n =>
      _localizations ?? lookupAppLocalizations(const Locale('en'));

  void updateLocalizations(AppLocalizations localizations) {
    _localizations = localizations;
  }

  String? addressForDeltaAccount(int deltaAccountId) =>
      _transport.selfJidForAccount(deltaAccountId);

  int? get principalDeltaAccountId =>
      activeAccount == null ? null : _transport.primaryAccountId;

  Future<List<int>> configuredDeltaAccountIds() async {
    if (kEnableDemoChats) {
      return const <int>[];
    }
    await _ensureReady();
    return List<int>.unmodifiable(
      _usableDeltaAccountIds(
        await _guardDeltaOperation(
          operation: 'list email accounts',
          body: _transport.accountIds,
        ),
      ),
    );
  }

  Future<bool> isAccountAddressAvailable(String address) async {
    await _ensureReady();
    final normalizedAddress = normalizedAddressValue(address);
    if (normalizedAddress == null) {
      return false;
    }
    try {
      await _accountBindingForAddress(normalizedAddress);
      return true;
    } on EmailProvisioningAccountUnavailableException {
      return false;
    }
  }

  Stream<List<int>> watchConfiguredDeltaAccountIds() {
    final refreshes = Stream<void>.multi((events) {
      final subscription =
          StreamGroup.merge<Object?>([
            readyTransitionStream,
            externalAccountsStream,
          ]).listen(
            (_) => events.add(null),
            onError: events.addError,
            onDone: events.close,
          );
      events
        ..onCancel = subscription.cancel
        ..onPause = subscription.pause
        ..onResume = subscription.resume
        ..add(null);
    });
    return refreshes
        .asyncMap((_) async => await configuredDeltaAccountIds())
        .handleError(
          (Object error, StackTrace stackTrace) {},
          test: (Object? error) =>
              error is EmailServiceException ||
              error is EmailProvisioningException,
        );
  }

  late final EmailBlockingService blocking;

  EmailDeltaRuntime? _listenerTransport;
  void Function(DeltaCoreEvent)? _listenerCallback;
  final Map<int, DeltaEventConsumer> _deltaEventConsumers = {};
  final Map<(int, int), _EmailSubmissionRecord> _pendingSubmissionRecords = {};

  Future<void> _deltaOperationQueue = Future<void>.value();
  int _deltaOperationQueueEpoch = 0;

  _EmailRuntimePhase _runtimePhase = _EmailRuntimePhase.stopped;
  Future<void>? _startFuture;
  Future<void>? _stopFuture;
  EmailDeltaRuntime? _stopFutureTransport;
  Future<bool>? _pendingNativeCleanup;
  final _authFailureController =
      StreamController<EmailAuthenticationFailure>.broadcast(sync: true);
  final _authenticationEvidenceController =
      StreamController<DeltaAuthenticationEvidence>.broadcast(sync: true);
  final Map<int, DeltaAuthenticationEvidence> _authenticatedNativeSessions = {};
  final Map<(int, String), int> _authenticationAttempts = {};

  final _externalAccountsController =
      StreamController<ExternalEmailAccountsSnapshot>.broadcast(sync: true);
  ExternalEmailAccountsSnapshot _externalAccounts =
      ExternalEmailAccountsSnapshot.empty;
  final Map<String, ExternalEmailAccountFailure>
  _externalAuthenticationFailures = {};
  final Map<String, ExternalEmailAccountFailure> _externalAccountFailures = {};
  final AsyncQueue _externalAccountQueue = AsyncQueue();
  _ExternalEmailAccountOperation? _externalAccountOperation;
  final HostedAccountService? _hostedAccountService;
  StreamSubscription<HostedAccountSnapshot>? _hostedAccountSubscription;
  bool _foregroundKeepaliveEnabled = false;
  bool _foregroundKeepaliveLeaseAcquired = false;
  int _foregroundKeepaliveOperationId = 0;
  Timer? _contactsSyncTimer;
  final _syncStateController = StreamController<EmailSyncState>.broadcast(
    sync: true,
  );
  final _successfulEmailSendController =
      StreamController<EmailSendSuccess>.broadcast(sync: true);
  final _providerSpamMoveController =
      StreamController<ProviderSpamMoveUpdate>.broadcast(sync: true);
  StreamSubscription<void>? _providerSpamMoveSubscription;
  late final StreamSubscription<void> _providerSpamMoveReadySubscription;
  late final StreamSubscription<void> _emailBlocklistCoreReadySubscription;
  Future<void>? _providerSpamMoveObserverStart;
  Completer<void>? _providerSpamMoveObserverReady;
  Map<Object, List<Message>> _pendingProviderSpamMoves = {};
  final Map<Object, ({bool spam, ProviderSpamMovePhase phase})>
  _providerSpamMoveUpdates = {};
  final _readyTransitionController = StreamController<void>.broadcast(
    sync: true,
  );
  EmailSyncState _syncState = const EmailSyncState.uninitialized();
  Timer? _connectivityDowngradeTimer;
  int? _pendingConnectivityLevel;
  int? _lastConnectivityValue;
  int? _lastLoggedConnectivityValue;
  DateTime? _lastConnectivityLoggedAt;
  DateTime? _lastHealthyConnectivityReadAt;
  Future<int?>? _connectivityRefreshTask;
  int _suppressedConnectivityChangedEvents = 0;
  final AsyncQueue _channelOverflowRecoveryQueue = AsyncQueue();
  EmailImapCapabilities _imapCapabilities = const EmailImapCapabilities(
    idleSupported: false,
    connectionLimit: _imapConnectionLimitSingle,
    idleCutoff: _imapIdleKeepaliveInterval,
  );
  DateTime? _imapCapabilitiesCheckedAt;
  bool _imapCapabilitiesResolved = false;

  String? _provisioningBlockedScope;

  Future<bool>? _backgroundFetchInFlight;
  final AsyncQueue _backgroundFetchQueue = AsyncQueue();

  final historyImports = HistoryImports();
  final _initialInboxImports = <int, _InitialInboxImport>{};
  Future<void>? _pendingExistingHistoryImportTask;
  int _existingHistoryImportSessionOperationId = 0;
  final Map<int, int> _existingHistoryImportAccountOperationIds = <int, int>{};
  final Set<int> _pendingExistingHistoryImportAccountIds = <int>{};
  final Set<String> _emailHistoryImportPromptSnoozedScopes = <String>{};
  final Set<String> _deltaProjectionCursorRepairCompletedKeys = <String>{};

  String get _emailHistoryImportPromptId => 'email_history_import_v1';

  String _deltaProjectionCursorPromptId(int accountId) =>
      'email_delta_projection_cursor_v1_$accountId';

  Timer? _imapSyncTimer;
  Object? _imapSyncLoopToken;
  final AsyncQueue _imapSyncQueue = AsyncQueue();
  final AsyncQueue _networkSignalQueue = AsyncQueue();
  final AsyncQueue _networkTransitionQueue = AsyncQueue();
  final AsyncQueue _reconnectCatchUpQueue = AsyncQueue();
  final AsyncQueue _reconnectRestartQueue = AsyncQueue();
  final AsyncQueue _contactsSyncQueue = AsyncQueue();
  final AsyncQueue _chatlistSyncQueue = AsyncQueue();
  final AsyncQueue _emailBlocklistCoreStateQueue = AsyncQueue();

  final Map<int?, Future<void>> _chatlistRefreshTasks = {};
  DateTime? _lastChatlistRefreshCompletedAt;
  int? _lastChatlistRefreshCompletedAccountId;
  final _contentPreparationController =
      StreamController<EmailContentPreparationSnapshot>.broadcast(sync: true);
  EmailContentPreparationSnapshot _contentPreparationSnapshot =
      EmailContentPreparationSnapshot.empty;
  int _contentPreparationRevision = 0;
  int _contentPreparationGeneration = 0;
  final _originalContentController =
      StreamController<EmailOriginalContentSnapshot>.broadcast(sync: true);
  EmailOriginalContentSnapshot _originalContentSnapshot =
      EmailOriginalContentSnapshot.empty;
  int _originalContentRevision = 0;
  int _originalContentGeneration = 0;
  final Map<EmailContentJobKey, String> _emailOriginalHtmlByKey =
      <EmailContentJobKey, String>{};
  final Set<EmailContentJobKey> _emailOriginalLoadingKeys =
      <EmailContentJobKey>{};
  final Set<EmailContentJobKey> _emailOriginalUnavailableKeys =
      <EmailContentJobKey>{};
  final Map<String, Map<EmailContentJobKey, Message>>
  _visibleEmailContentMessagesByChatJid =
      <String, Map<EmailContentJobKey, Message>>{};
  final Queue<_EmailContentBodyTask> _emailContentBodyPendingTasks =
      Queue<_EmailContentBodyTask>();
  final Map<EmailContentJobKey, _EmailContentBodyTask>
  _emailContentBodyTasksByKey = <EmailContentJobKey, _EmailContentBodyTask>{};
  int _emailContentBodyActiveCount = 0;
  final Queue<_EmailContentHtmlDerivationTask>
  _emailContentHtmlDerivationPendingTasks =
      Queue<_EmailContentHtmlDerivationTask>();
  final Map<String, _EmailContentHtmlDerivationTask>
  _emailContentHtmlDerivationTasksByDigest =
      <String, _EmailContentHtmlDerivationTask>{};
  int _emailContentHtmlDerivationActiveCount = 0;
  final Map<EmailContentJobKey, List<Completer<bool>>>
  _emailContentPreparationWaiters =
      <EmailContentJobKey, List<Completer<bool>>>{};
  final Map<EmailContentJobKey, _EmailContentRetryDeferral>
  _emailContentRetryDeferrals =
      <EmailContentJobKey, _EmailContentRetryDeferral>{};
  Timer? _emailContentRetryTimer;
  final AsyncQueue _readStateQueue = AsyncQueue();
  final Map<
    ({String credentialScope, String chatId, bool Function()? canMarkNoticed}),
    Future<EmailChatNoticeSyncResult>
  >
  _noticeSyncInFlight = {};
  final AsyncQueue _mdnConfigQueue = AsyncQueue();
  _EmailNetworkTransition? _pendingNetworkTransition;
  _EmailNetworkTransition? _activeNetworkTransition;
  final Set<Future<void>> _activeAppDatabaseOperations = <Future<void>>{};
  int _profileTraceSequence = 0;

  void updateEndpointConfig(EndpointConfig config) {
    _endpointConfig = config;
    if (!config.smtpEnabled) {
      _setEmailHistoryImportPromptStatus(
        EmailHistoryImportPromptStatus.hidden,
        source: _EmailSyncSource.unknown,
      );
    }
  }

  String _nextTraceId(String operation) {
    _profileTraceSequence += 1;
    return '$operation#$_profileTraceSequence';
  }

  void _traceEmailOperation(
    String operation,
    String phase, {
    String? id,
    Map<String, Object?> fields = const <String, Object?>{},
  }) {}

  String _traceCaller(StackTrace stackTrace) {
    for (final line in stackTrace.toString().split('\n').skip(1)) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.contains('email_service.dart')) {
        continue;
      }
      return trimmed;
    }
    return 'unknown';
  }

  Future<void> _handleMailPushHint() async {
    final id = _nextTraceId('email.mailPush');
    final stopwatch = Stopwatch()..start();
    _traceEmailOperation(
      'email.mailPush',
      'start',
      id: id,
      fields: <String, Object?>{
        'smtpEnabled': _endpointConfig.smtpEnabled,
        'runtime': _runtimePhase.name,
        'hasSession': hasActiveSession,
        'ioRunning': _transport.isIoRunning,
        'caller': _traceCaller(StackTrace.current),
      },
    );
    if (!_endpointConfig.smtpEnabled) {
      _traceEmailOperation(
        'email.mailPush',
        'skip',
        id: id,
        fields: <String, Object?>{
          'reason': 'smtpDisabled',
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return;
    }
    try {
      await _refreshForMailPushHint(id);
      _traceEmailOperation(
        'email.mailPush',
        'end',
        id: id,
        fields: <String, Object?>{
          'result': 'completed',
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
    } on Exception catch (error, stackTrace) {
      _traceEmailOperation(
        'email.mailPush',
        'error',
        id: id,
        fields: <String, Object?>{
          'result': error.runtimeType,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      _log.warning('Email mail-push refresh failed.', error, stackTrace);
    }
  }

  Future<void> _refreshForMailPushHint(String traceId) async {
    await _requestEmailCatchUp(
      _EmailCatchUpReason.mailPushHint,
      parentTraceId: traceId,
    );
  }

  Future<_EmailCatchUpResult> _requestEmailCatchUp(
    _EmailCatchUpReason reason, {
    String? parentTraceId,
  }) {
    final epoch = _deltaOperationQueueEpoch;
    final queue = switch (_catchUpQueueFor(reason)) {
      _EmailCatchUpQueue.none => null,
      _EmailCatchUpQueue.imapSync => _imapSyncQueue,
      _EmailCatchUpQueue.channelOverflow => _channelOverflowRecoveryQueue,
      _EmailCatchUpQueue.reconnectCatchUp => _reconnectCatchUpQueue,
    };
    Future<_EmailCatchUpResult> run() =>
        _runEmailCatchUp(reason, parentTraceId: parentTraceId, epoch: epoch);
    return queue == null ? run() : queue.run(run);
  }

  Future<_EmailCatchUpResult> _runEmailCatchUp(
    _EmailCatchUpReason reason, {
    String? parentTraceId,
    required int epoch,
  }) async {
    bool isStillRelevant() =>
        epoch == _deltaOperationQueueEpoch && !_blocksRuntimeReentry;
    if (!isStillRelevant()) return _EmailCatchUpResult.skipped;
    final traceId = _nextTraceId('email.catchUp');
    final stopwatch = Stopwatch()..start();
    final fetchTimeout = _catchUpFetchTimeout(reason);
    final shouldFetch = fetchTimeout != null;
    final ioRunningAtStart = _transport.isIoRunning;
    final queue = _catchUpQueueFor(reason);
    _traceEmailOperation(
      'email.catchUp',
      'start',
      id: traceId,
      fields: <String, Object?>{
        'reason': reason.name,
        'parent': parentTraceId,
        'queue': queue.name,
        'runtime': _runtimePhase.name,
        'syncStatus': _syncState.status.name,
        'ioRunning': ioRunningAtStart,
        'fetchPolicy': switch (reason) {
          _EmailCatchUpReason.homeUnreadRefresh ||
          _EmailCatchUpReason.homeHistoryRefresh => 'always',
          _ => shouldFetch ? 'ifIdle' : 'none',
        },
        'projectPolicy': _catchUpProjectPolicyLabel(reason),
        'fetchInFlight': _backgroundFetchInFlight != null,
        'projectionInFlight': _chatlistRefreshTasks.isNotEmpty,
        'connectivityInFlight': _connectivityRefreshTask != null,
      },
    );
    if (!await _ensureBackgroundSyncReady()) {
      if (reason == _EmailCatchUpReason.incomingMsgBunch) {
        await _flushQueuedNotifications();
      }
      _traceEmailOperation(
        'email.catchUp',
        'skip',
        id: traceId,
        fields: <String, Object?>{
          'reason': reason.name,
          'result': 'backgroundSyncNotReady',
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return _EmailCatchUpResult.skipped;
    }
    if (!isStillRelevant()) {
      _traceEmailOperation(
        'email.catchUp',
        'skip',
        id: traceId,
        fields: <String, Object?>{
          'reason': reason.name,
          'result': 'notRelevant',
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return _EmailCatchUpResult.skipped;
    }

    var ioRunningForFetch = _transport.isIoRunning;
    if (reason == _EmailCatchUpReason.channelOverflow) {
      _updateSyncState(
        EmailSyncState.recovering(_l10n.emailSyncMessageRefreshing),
        source: _EmailSyncSource.channelOverflow,
      );
    }
    if (_shouldRefreshImapCapabilitiesForCatchUp(reason)) {
      await _refreshImapCapabilities();
      if (!isStillRelevant()) {
        _traceEmailOperation(
          'email.catchUp',
          'skip',
          id: traceId,
          fields: <String, Object?>{
            'reason': reason.name,
            'result': 'notRelevantAfterCapabilities',
            'elapsedMs': stopwatch.elapsedMilliseconds,
          },
        );
        return _EmailCatchUpResult.skipped;
      }
      ioRunningForFetch = _transport.isIoRunning;
    }

    var fetchDecision = _EmailCatchUpFetchDecision.none;
    var fetched = false;
    if (_shouldPrepareDeltaProjectionCursorBeforeFetch(reason)) {
      await _ensureDeltaProjectionCursorsForCatchUp();
      if (!isStillRelevant()) return _EmailCatchUpResult.skipped;
    }
    if (shouldFetch) {
      if (ioRunningForFetch &&
          reason != _EmailCatchUpReason.homeUnreadRefresh &&
          reason != _EmailCatchUpReason.homeHistoryRefresh) {
        fetchDecision = _EmailCatchUpFetchDecision.skippedIoRunning;
      } else {
        fetchDecision = _EmailCatchUpFetchDecision.attempted;
        fetched = await performBackgroundFetch(timeout: fetchTimeout);
      }
    }
    final ioRunningAfterFetch = _transport.isIoRunning;
    if (!isStillRelevant()) {
      _traceEmailOperation(
        'email.catchUp',
        'skip',
        id: traceId,
        fields: <String, Object?>{
          'reason': reason.name,
          'result': 'notRelevantAfterFetch',
          'fetchDecision': fetchDecision.name,
          'fetched': fetched,
          'ioRunningAfterFetch': ioRunningAfterFetch,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return _EmailCatchUpResult(
        fetchDecision: fetchDecision,
        projectDecision: _EmailCatchUpProjectDecision.none,
        fetched: fetched,
      );
    }

    var networkNotified = false;
    if (_shouldNotifyNetworkForCatchUp(
      reason: reason,
      fetched: fetched,
      ioRunning: ioRunningAfterFetch,
    )) {
      await _notifyTransportNetworkAvailable();
      networkNotified = true;
    }

    if (!isStillRelevant() || !_acceptsRuntimeWork) {
      _traceEmailOperation(
        'email.catchUp',
        'skip',
        id: traceId,
        fields: <String, Object?>{
          'reason': reason.name,
          'result': 'backgroundSyncStoppedAfterFetch',
          'fetchDecision': fetchDecision.name,
          'fetched': fetched,
          'ioRunningAfterFetch': ioRunningAfterFetch,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return _EmailCatchUpResult(
        fetchDecision: fetchDecision,
        projectDecision: _EmailCatchUpProjectDecision.none,
        fetched: fetched,
        networkNotified: networkNotified,
      );
    }
    final ioRunningForProjection = _transport.isIoRunning;

    final projectDecision = _projectDecisionForCatchUp(
      reason: reason,
      fetched: fetched,
      ioRunning: ioRunningForProjection,
    );
    var projected = false;
    var projectedMessageCount = 0;
    var projectedFreshIdCount = 0;
    var projectedAffectedChatCount = 0;
    String? fullSnapshotFallbackReason;
    if (projectDecision == _EmailCatchUpProjectDecision.requested) {
      await refreshChatlistFromCore(
        source: reason.name,
        force: _catchUpBypassesRecentProjectionSuppression(
          reason: reason,
          fetched: fetched,
          ioRunning: ioRunningForProjection,
        ),
      );
      projected = true;
    } else if (projectDecision == _EmailCatchUpProjectDecision.incremental ||
        projectDecision ==
            _EmailCatchUpProjectDecision.incrementalWithSnapshotFallback) {
      final incrementalProjection =
          _shouldProjectDeltaMessageCursorForCatchUp(reason)
          ? await _syncIncrementalFromCore(
              isStillRelevant: isStillRelevant,
              includeNoticedUnread:
                  reason == _EmailCatchUpReason.homeUnreadRefresh ||
                  reason == _EmailCatchUpReason.foregroundResume,
              reconcileProviderSpam:
                  reason == _EmailCatchUpReason.foregroundResume,
            )
          : await _syncFreshFromCore(
              isStillRelevant: isStillRelevant,
              includeNoticedUnread:
                  reason == _EmailCatchUpReason.homeUnreadRefresh ||
                  reason == _EmailCatchUpReason.foregroundResume,
              reconcileProviderSpam:
                  reason == _EmailCatchUpReason.foregroundResume,
            );
      if (!isStillRelevant()) return _EmailCatchUpResult.skipped;
      projectedMessageCount = incrementalProjection.syncedMessageCount;
      projectedFreshIdCount = incrementalProjection.freshIdCount;
      projectedAffectedChatCount = incrementalProjection.affectedChatCount;
      projected = true;
      fullSnapshotFallbackReason = _incrementalCatchUpSnapshotFallbackReason(
        reason: reason,
        freshProjection: incrementalProjection,
        ioRunning: ioRunningForProjection,
      );
      if (fullSnapshotFallbackReason != null) {
        await refreshChatlistFromCore(source: reason.name);
      } else if (_pendingSubmissionRecords.isNotEmpty) {
        await _chatlistSyncQueue.run(() => _retrySubmissionRecords());
      }
    }
    if (!isStillRelevant()) return _EmailCatchUpResult.skipped;
    if (_shouldFlushNotificationsForCatchUp(reason)) {
      await _flushQueuedNotifications();
    }
    final connectivitySource = _connectivitySourceForCatchUp(reason);
    if (connectivitySource != null) {
      await _refreshConnectivityState(
        source: connectivitySource,
        recoveryCompleted: _catchUpRecoveryCompleted(
          reason: reason,
          fetched: fetched,
          ioRunning: ioRunningForProjection,
        ),
      );
    }

    final result = _EmailCatchUpResult(
      fetchDecision: fetchDecision,
      projectDecision: projectDecision,
      fetched: fetched,
      projected: projected,
      projectedMessageCount: projectedMessageCount,
      projectedFreshIdCount: projectedFreshIdCount,
      projectedAffectedChatCount: projectedAffectedChatCount,
      networkNotified: networkNotified,
    );
    _traceEmailOperation(
      'email.catchUp',
      'end',
      id: traceId,
      fields: <String, Object?>{
        'reason': reason.name,
        'fetchDecision': fetchDecision.name,
        'fetched': fetched,
        'ioRunningAtStart': ioRunningAtStart,
        'ioRunningForFetch': ioRunningForFetch,
        'ioRunningForProjection': ioRunningForProjection,
        'projectDecision': projectDecision.name,
        'projected': projected,
        'projectedMessageCount': projectedMessageCount,
        'projectedFreshIdCount': projectedFreshIdCount,
        'projectedAffectedChatCount': projectedAffectedChatCount,
        'fullSnapshotFallback': fullSnapshotFallbackReason,
        'networkNotified': networkNotified,
        'syncStatus': _syncState.status.name,
        'elapsedMs': stopwatch.elapsedMilliseconds,
      },
    );
    if (projected) {
      await _refreshEmailHistoryImportPromptStatus();
    }
    return result;
  }

  _EmailCatchUpQueue _catchUpQueueFor(_EmailCatchUpReason reason) {
    switch (reason) {
      case _EmailCatchUpReason.mailPushHint:
        return _EmailCatchUpQueue.imapSync;
      case _EmailCatchUpReason.channelOverflow:
        return _EmailCatchUpQueue.channelOverflow;
      case _EmailCatchUpReason.foregroundResume:
      case _EmailCatchUpReason.reconnectCatchUp:
        return _EmailCatchUpQueue.reconnectCatchUp;
      case _EmailCatchUpReason.homeUnreadRefresh:
      case _EmailCatchUpReason.homeHistoryRefresh:
      case _EmailCatchUpReason.syncInboxAndSent:
      case _EmailCatchUpReason.backgroundFetchDone:
      case _EmailCatchUpReason.incomingMsgBunch:
        return _EmailCatchUpQueue.none;
    }
  }

  Duration? _catchUpFetchTimeout(_EmailCatchUpReason reason) {
    switch (reason) {
      case _EmailCatchUpReason.mailPushHint:
      case _EmailCatchUpReason.homeUnreadRefresh:
      case _EmailCatchUpReason.homeHistoryRefresh:
      case _EmailCatchUpReason.channelOverflow:
      case _EmailCatchUpReason.foregroundResume:
      case _EmailCatchUpReason.reconnectCatchUp:
        return _foregroundFetchTimeout;
      case _EmailCatchUpReason.syncInboxAndSent:
        return _imapSyncFetchTimeout;
      case _EmailCatchUpReason.backgroundFetchDone:
      case _EmailCatchUpReason.incomingMsgBunch:
        return null;
    }
  }

  String _catchUpProjectPolicyLabel(_EmailCatchUpReason reason) {
    switch (reason) {
      case _EmailCatchUpReason.mailPushHint:
        return 'incrementalAfterFetchOrIoRunning';
      case _EmailCatchUpReason.incomingMsgBunch:
        return 'incrementalWithFallback';
      case _EmailCatchUpReason.homeUnreadRefresh:
      case _EmailCatchUpReason.homeHistoryRefresh:
        return 'incrementalThenImport';
      case _EmailCatchUpReason.foregroundResume:
        return 'unreadAfterFetchOrResume';
      case _EmailCatchUpReason.syncInboxAndSent:
      case _EmailCatchUpReason.backgroundFetchDone:
      case _EmailCatchUpReason.channelOverflow:
      case _EmailCatchUpReason.reconnectCatchUp:
        return 'always';
    }
  }

  _EmailCatchUpProjectDecision _projectDecisionForCatchUp({
    required _EmailCatchUpReason reason,
    required bool fetched,
    required bool ioRunning,
  }) {
    switch (reason) {
      case _EmailCatchUpReason.mailPushHint:
        return fetched || ioRunning
            ? _EmailCatchUpProjectDecision.incrementalWithSnapshotFallback
            : _EmailCatchUpProjectDecision.skippedFetchFailed;
      case _EmailCatchUpReason.incomingMsgBunch:
        return _EmailCatchUpProjectDecision.incrementalWithSnapshotFallback;
      case _EmailCatchUpReason.foregroundResume:
      case _EmailCatchUpReason.homeUnreadRefresh:
      case _EmailCatchUpReason.homeHistoryRefresh:
        return _EmailCatchUpProjectDecision.incremental;
      case _EmailCatchUpReason.syncInboxAndSent:
      case _EmailCatchUpReason.backgroundFetchDone:
      case _EmailCatchUpReason.channelOverflow:
      case _EmailCatchUpReason.reconnectCatchUp:
        return _EmailCatchUpProjectDecision.requested;
    }
  }

  String? _incrementalCatchUpSnapshotFallbackReason({
    required _EmailCatchUpReason reason,
    required _EmailFreshProjectionResult freshProjection,
    required bool ioRunning,
  }) {
    if (freshProjection.hadFreshIds || freshProjection.projectedLocalState) {
      return null;
    }
    if (_hasRecentChatlistRefreshCovering(accountId: null)) {
      return null;
    }
    switch (reason) {
      case _EmailCatchUpReason.incomingMsgBunch:
        return 'emptyIncremental';
      case _EmailCatchUpReason.mailPushHint:
        return ioRunning ? null : 'emptyIncrementalAfterFetch';
      case _EmailCatchUpReason.homeUnreadRefresh:
      case _EmailCatchUpReason.homeHistoryRefresh:
      case _EmailCatchUpReason.syncInboxAndSent:
      case _EmailCatchUpReason.backgroundFetchDone:
      case _EmailCatchUpReason.channelOverflow:
      case _EmailCatchUpReason.foregroundResume:
      case _EmailCatchUpReason.reconnectCatchUp:
        return null;
    }
  }

  bool _catchUpBypassesRecentProjectionSuppression({
    required _EmailCatchUpReason reason,
    required bool fetched,
    required bool ioRunning,
  }) {
    if (fetched) {
      return true;
    }
    switch (reason) {
      case _EmailCatchUpReason.syncInboxAndSent:
      case _EmailCatchUpReason.backgroundFetchDone:
      case _EmailCatchUpReason.channelOverflow:
      case _EmailCatchUpReason.reconnectCatchUp:
        return true;
      case _EmailCatchUpReason.incomingMsgBunch:
      case _EmailCatchUpReason.foregroundResume:
        return false;
      case _EmailCatchUpReason.mailPushHint:
        return ioRunning;
      case _EmailCatchUpReason.homeUnreadRefresh:
      case _EmailCatchUpReason.homeHistoryRefresh:
        return false;
    }
  }

  bool _shouldNotifyNetworkForCatchUp({
    required _EmailCatchUpReason reason,
    required bool fetched,
    required bool ioRunning,
  }) {
    if (fetched) {
      return false;
    }
    switch (reason) {
      case _EmailCatchUpReason.channelOverflow:
        return true;
      case _EmailCatchUpReason.mailPushHint:
        return !ioRunning;
      case _EmailCatchUpReason.homeUnreadRefresh:
      case _EmailCatchUpReason.homeHistoryRefresh:
      case _EmailCatchUpReason.syncInboxAndSent:
      case _EmailCatchUpReason.backgroundFetchDone:
      case _EmailCatchUpReason.incomingMsgBunch:
      case _EmailCatchUpReason.foregroundResume:
      case _EmailCatchUpReason.reconnectCatchUp:
        return false;
    }
  }

  bool _shouldRefreshImapCapabilitiesForCatchUp(_EmailCatchUpReason reason) {
    switch (reason) {
      case _EmailCatchUpReason.reconnectCatchUp:
        return true;
      case _EmailCatchUpReason.mailPushHint:
      case _EmailCatchUpReason.homeUnreadRefresh:
      case _EmailCatchUpReason.homeHistoryRefresh:
      case _EmailCatchUpReason.syncInboxAndSent:
      case _EmailCatchUpReason.backgroundFetchDone:
      case _EmailCatchUpReason.incomingMsgBunch:
      case _EmailCatchUpReason.channelOverflow:
      case _EmailCatchUpReason.foregroundResume:
        return false;
    }
  }

  bool _shouldFlushNotificationsForCatchUp(_EmailCatchUpReason reason) {
    switch (reason) {
      case _EmailCatchUpReason.mailPushHint:
      case _EmailCatchUpReason.incomingMsgBunch:
        return true;
      case _EmailCatchUpReason.homeUnreadRefresh:
      case _EmailCatchUpReason.homeHistoryRefresh:
      case _EmailCatchUpReason.syncInboxAndSent:
      case _EmailCatchUpReason.backgroundFetchDone:
      case _EmailCatchUpReason.channelOverflow:
      case _EmailCatchUpReason.foregroundResume:
      case _EmailCatchUpReason.reconnectCatchUp:
        return false;
    }
  }

  _EmailSyncSource? _connectivitySourceForCatchUp(_EmailCatchUpReason reason) {
    switch (reason) {
      case _EmailCatchUpReason.mailPushHint:
        return _EmailSyncSource.mailPushHint;
      case _EmailCatchUpReason.homeUnreadRefresh:
      case _EmailCatchUpReason.homeHistoryRefresh:
      case _EmailCatchUpReason.backgroundFetchDone:
        return _EmailSyncSource.backgroundFetchDone;
      case _EmailCatchUpReason.channelOverflow:
        return _EmailSyncSource.channelOverflowComplete;
      case _EmailCatchUpReason.foregroundResume:
      case _EmailCatchUpReason.reconnectCatchUp:
        return _EmailSyncSource.reconnectCatchUp;
      case _EmailCatchUpReason.syncInboxAndSent:
      case _EmailCatchUpReason.incomingMsgBunch:
        return null;
    }
  }

  bool _catchUpRecoveryCompleted({
    required _EmailCatchUpReason reason,
    required bool fetched,
    required bool ioRunning,
  }) {
    switch (reason) {
      case _EmailCatchUpReason.mailPushHint:
        return fetched || ioRunning;
      case _EmailCatchUpReason.homeUnreadRefresh:
      case _EmailCatchUpReason.homeHistoryRefresh:
      case _EmailCatchUpReason.backgroundFetchDone:
        return fetched || reason == _EmailCatchUpReason.backgroundFetchDone;
      case _EmailCatchUpReason.channelOverflow:
        return false;
      case _EmailCatchUpReason.foregroundResume:
        return fetched || ioRunning;
      case _EmailCatchUpReason.reconnectCatchUp:
        return true;
      case _EmailCatchUpReason.syncInboxAndSent:
      case _EmailCatchUpReason.incomingMsgBunch:
        return false;
    }
  }

  Future<void> updateEmailReadReceiptsEnabled(bool enabled) async {
    if (_emailReadReceiptsEnabled == enabled) {
      return;
    }
    _emailReadReceiptsEnabled = enabled;
    if (_nativeCleanupPending || !_acceptsRuntimeWork) {
      return;
    }
    await _mdnConfigQueue.run(
      () => _applyEmailReadReceiptPreference(enabled: enabled),
    );
  }

  void updateEmailEncryptionBetaSettings(Map<String, bool> enabledByAddress) {
    _emailEncryptionBetaEnabledByAddress = _normalizedEncryptionBetaMap(
      enabledByAddress,
    );
    _transport.updateEmailEncryptionBetaSettings(
      _emailEncryptionBetaEnabledByAddress,
    );
  }

  void _configureTransport(EmailDeltaRuntime transport) {
    _deltaEventConsumers.clear();
    transport.updateDatabaseOperationTracker(_trackAppDatabaseOperation);
    transport.updateStorageRelocationHandler((prefix, paths) {
      return _trackAppDatabaseOperation(() async {
        if (!identical(transport, _transport) ||
            prefix != _databasePrefix ||
            _blocksRuntimeReentry) {
          throw const EmailDeltaStorageRelocationCancelledException();
        }
        final database = await _databaseBuilder();
        if (!identical(transport, _transport) ||
            prefix != _databasePrefix ||
            _blocksRuntimeReentry) {
          throw const EmailDeltaStorageRelocationCancelledException();
        }
        await database.relocateFileMetadataPaths(paths);
      });
    });
    transport.updateEmailEncryptionBetaSettings(
      _emailEncryptionBetaEnabledByAddress,
    );
    transport.onRuntimeRestarted = _scheduleRuntimeRestartRecovery;
  }

  void _scheduleRuntimeRestartRecovery() {
    _enqueueDeltaOperation(
      _recoverAfterRuntimeRestart,
      operationName: _deltaQueueOperationNameRuntimeRestartRecovery,
    );
  }

  Future<void> _recoverAfterRuntimeRestart() async {
    if (_provisioningBlockedScope != null || !hasActiveSession) {
      return;
    }
    await _refreshChatlistSnapshotOnMain();
    final accountIds = await _deltaAccountIdsForScope(null);
    for (final accountId in accountIds) {
      await _runLinkedAccountFailureIsolated(
        accountId: accountId,
        operation: 'recover outgoing email statuses',
        body: () => _deltaConsumerForAccount(
          accountId,
        ).recoverOutgoingMessageStatuses(),
      );
    }
  }

  Future<EmailEncryptionAccountInfo?> activeEncryptionAccountInfo() async {
    final scope = _activeCredentialScope;
    if (_activeAccount == null || scope == null) {
      return null;
    }
    final binding = await _accountBindingForScope(scope: scope);
    final keyId = await _transport.getCoreConfig(
      _openPgpKeyIdConfigKey,
      accountId: binding.deltaAccountId,
    );
    return EmailEncryptionAccountInfo(
      normalizedAddress: binding.address,
      deltaAccountId: binding.deltaAccountId,
      hasSelfKey: keyId != null && keyId.trim().isNotEmpty,
    );
  }

  Future<EmailOpenPgpKeyMetadata> inspectEmailEncryptionPrivateKey(
    File source,
  ) async {
    await _ensureReady();
    final account = await _requireActiveEncryptionAccount();
    final operationDirectory = await _createEmailEncryptionOperationDirectory();
    try {
      final importFile = await _prepareEmailEncryptionImportFile(
        source: source,
        operationDirectory: operationDirectory,
      );
      final metadata = await _inspectOpenPgpKeyFile(
        file: importFile,
        expectedAddress: account.address,
        expectedKind: DeltaOpenPgpKeyKind.private,
      );
      if (!metadata.hasEncryptionCapability) {
        throw const EmailEncryptionUnsupportedKeyFormatException();
      }
      return metadata;
    } on EmailEncryptionKeyException {
      rethrow;
    } on DeltaSafeException {
      throw const EmailEncryptionUnsupportedKeyFormatException();
    } on FileSystemException {
      throw const EmailEncryptionUnsupportedKeyFormatException();
    } on FormatException {
      throw const EmailEncryptionUnsupportedKeyFormatException();
    } finally {
      await _cleanupEmailEncryptionOperationDirectory(operationDirectory);
    }
  }

  Future<EmailEncryptionAccountInfo> importEmailEncryptionPrivateKey(
    File source, {
    required String expectedFingerprint,
    required bool allowIdentityMismatch,
  }) async {
    await _ensureReady();
    final account = await _requireActiveEncryptionAccount();
    final operationDirectory = await _createEmailEncryptionOperationDirectory();
    try {
      final importFile = await _prepareEmailEncryptionImportFile(
        source: source,
        operationDirectory: operationDirectory,
      );
      final metadata = await _inspectOpenPgpKeyFile(
        file: importFile,
        expectedAddress: account.address,
        expectedKind: DeltaOpenPgpKeyKind.private,
      );
      if (!metadata.hasEncryptionCapability ||
          metadata.fingerprint != expectedFingerprint ||
          (!metadata.hasExpectedAddress && !allowIdentityMismatch)) {
        throw const EmailEncryptionImportFailedException();
      }
      await _transport.runImex(
        mode: DeltaImexMode.importSelfKeys,
        path: importFile.path,
        accountId: account.deltaAccountId,
      );
      await _verifyEmailEncryptionKey(
        account,
        failure: const EmailEncryptionImportFailedException(),
      );
      return EmailEncryptionAccountInfo(
        normalizedAddress: account.address,
        deltaAccountId: account.deltaAccountId,
        hasSelfKey: true,
      );
    } on EmailEncryptionKeyException {
      rethrow;
    } on DeltaSafeException {
      throw const EmailEncryptionImportFailedException();
    } on EmailDeltaImexException {
      throw const EmailEncryptionImportFailedException();
    } on FileSystemException {
      throw const EmailEncryptionImportFailedException();
    } on FormatException {
      throw const EmailEncryptionImportFailedException();
    } finally {
      await _cleanupEmailEncryptionOperationDirectory(operationDirectory);
    }
  }

  Future<EmailTrustedContactKey?> trustedContactKeyForAddress(
    String address,
  ) async {
    await _ensureReady();
    final account = await _requireActiveEncryptionAccount();
    final normalized = normalizedAddressValue(address);
    if (normalized == null || normalized.isEmpty) {
      return null;
    }
    final db = await _databaseBuilder();
    final data = await db.getEmailTrustedContactKey(
      deltaAccountId: account.deltaAccountId,
      address: normalized,
    );
    return data == null ? null : EmailTrustedContactKey.fromData(data);
  }

  Future<EmailOpenPgpKeyMetadata> inspectContactPublicKey({
    required String address,
    required File source,
  }) async {
    await _ensureReady();
    await _requireActiveEncryptionAccountForContactKey();
    final normalized = normalizedAddressValue(address);
    if (normalized == null || normalized.isEmpty) {
      throw const EmailContactKeyUnsupportedFormatException();
    }
    try {
      final armored = await _readSingleArmoredPublicKey(source);
      final metadata = await _inspectOpenPgpArmoredKey(
        armored: armored,
        expectedAddress: normalized,
        expectedKind: DeltaOpenPgpKeyKind.public,
      );
      if (!metadata.hasEncryptionCapability) {
        throw const EmailContactKeyUnsupportedFormatException();
      }
      return metadata;
    } on EmailContactKeyException {
      rethrow;
    } on DeltaSafeException {
      throw const EmailContactKeyUnsupportedFormatException();
    } on FileSystemException {
      throw const EmailContactKeyUnsupportedFormatException();
    } on FormatException {
      throw const EmailContactKeyUnsupportedFormatException();
    }
  }

  Future<EmailTrustedContactKey> importTrustedContactPublicKey({
    required String address,
    required String displayName,
    required File source,
    required EmailOpenPgpIdentityBinding identityBinding,
    required String expectedFingerprint,
  }) async {
    await _ensureReady();
    final account = await _requireActiveEncryptionAccountForContactKey();
    final normalized = normalizedAddressValue(address);
    if (normalized == null || normalized.isEmpty) {
      throw const EmailContactKeyUnsupportedFormatException();
    }
    try {
      final armored = await _readSingleArmoredPublicKey(source);
      final metadata = await _inspectOpenPgpArmoredKey(
        armored: armored,
        expectedAddress: normalized,
        expectedKind: DeltaOpenPgpKeyKind.public,
      );
      if (!metadata.hasEncryptionCapability ||
          metadata.fingerprint != expectedFingerprint ||
          (!metadata.hasExpectedAddress &&
              identityBinding != EmailOpenPgpIdentityBinding.userConfirmed)) {
        throw const EmailContactKeyImportFailedException();
      }
      final imported = await _transport.importContactPublicKey(
        address: normalized,
        displayName: displayName,
        armoredPublicKey: armored,
        accountId: account.deltaAccountId,
      );
      if (imported.contactId <= DeltaContactId.lastSpecial ||
          imported.chatId <= DeltaChatId.lastSpecial ||
          imported.metadata.fingerprint.trim().isEmpty ||
          imported.metadata.fingerprint != expectedFingerprint ||
          !imported.metadata.hasEncryptionCapability) {
        throw const EmailContactKeyImportFailedException();
      }
      final key = EmailTrustedContactKey(
        deltaAccountId: account.deltaAccountId,
        normalizedAddress: normalized,
        fingerprint: imported.metadata.fingerprint,
        deltaContactId: imported.contactId,
        deltaChatId: imported.chatId,
        identityBinding: identityBinding,
        userIds: imported.metadata.userIds,
        importedAt: DateTime.timestamp(),
      );
      final db = await _databaseBuilder();
      await db.upsertEmailTrustedContactKey(key.toData());
      return key;
    } on EmailContactKeyException {
      rethrow;
    } on DeltaSafeException {
      throw const EmailContactKeyImportFailedException();
    } on FileSystemException {
      throw const EmailContactKeyImportFailedException();
    } on FormatException {
      throw const EmailContactKeyImportFailedException();
    }
  }

  Future<void> removeTrustedContactPublicKey(String address) async {
    await _ensureReady();
    final account = await _requireActiveEncryptionAccountForContactKey();
    final normalized = normalizedAddressValue(address);
    if (normalized == null || normalized.isEmpty) {
      throw const EmailContactKeyRemoveFailedException();
    }
    final db = await _databaseBuilder();
    final key = await db.getEmailTrustedContactKey(
      deltaAccountId: account.deltaAccountId,
      address: normalized,
    );
    if (key == null) {
      return;
    }
    if (key.deltaContactId <= DeltaContactId.lastSpecial ||
        key.deltaChatId <= DeltaChatId.lastSpecial) {
      _log.warning(
        'Clearing invalid trusted OpenPGP key mapping with special Delta ids '
        'contact ${key.deltaContactId} chat ${key.deltaChatId} fingerprint '
        '${key.fingerprint} for $normalized on account '
        '${account.deltaAccountId}.',
      );
      await _deleteTrustedContactPublicKeyMapping(
        db: db,
        deltaAccountId: account.deltaAccountId,
        address: normalized,
        deltaChatId: key.deltaChatId,
      );
      return;
    }
    try {
      await _transport.removeContactPublicKey(
        address: normalized,
        fingerprint: key.fingerprint,
        contactId: key.deltaContactId,
        chatId: key.deltaChatId,
        accountId: account.deltaAccountId,
      );
    } on EmailContactKeyException {
      rethrow;
    } on DeltaSafeException catch (error, stackTrace) {
      _log.warning(
        'Delta failed to remove trusted OpenPGP key contact '
        '${key.deltaContactId} chat ${key.deltaChatId} fingerprint '
        '${key.fingerprint} for $normalized on account '
        '${account.deltaAccountId}; keeping local pinned key mapping.',
        error,
        stackTrace,
      );
      throw const EmailContactKeyRemoveFailedException();
    }
    await _deleteTrustedContactPublicKeyMapping(
      db: db,
      deltaAccountId: account.deltaAccountId,
      address: normalized,
      deltaChatId: key.deltaChatId,
    );
  }

  Future<void> _deleteTrustedContactPublicKeyMapping({
    required XmppDatabase db,
    required int deltaAccountId,
    required String address,
    required int deltaChatId,
  }) async {
    await db.deleteEmailTrustedContactKey(
      deltaAccountId: deltaAccountId,
      address: address,
    );
    await db.deleteEmailChatAccountsForDeltaChat(
      deltaAccountId: deltaAccountId,
      deltaChatId: deltaChatId,
    );
  }

  Future<EmailEncryptionKeyExport> createEmailEncryptionKeyExport() async {
    await _ensureReady();
    final account = await _requireActiveEncryptionAccount();
    final operationDirectory = await _createEmailEncryptionOperationDirectory();
    try {
      await _transport.runImex(
        mode: DeltaImexMode.exportSelfKeys,
        path: operationDirectory.path,
        accountId: account.deltaAccountId,
      );
      await _verifyEmailEncryptionKey(
        account,
        failure: const EmailEncryptionExportFailedException(),
      );
      final archive = await _zipEmailEncryptionExport(
        operationDirectory: operationDirectory,
        account: account,
      );
      final archiveBytes = await archive.readAsBytes();
      _validateEmailEncryptionExportArchiveBytes(
        archiveBytes,
        normalizedAddress: account.address,
        failure: const EmailEncryptionExportFailedException(),
      );
      return EmailEncryptionKeyExport(
        normalizedAddress: account.address,
        archiveBytes: archiveBytes,
      );
    } on EmailEncryptionKeyException {
      rethrow;
    } on EmailDeltaImexException {
      throw const EmailEncryptionExportFailedException();
    } on DeltaSafeException {
      throw const EmailEncryptionExportFailedException();
    } on FileSystemException {
      throw const EmailEncryptionExportFailedException();
    } on FormatException {
      throw const EmailEncryptionExportFailedException();
    } finally {
      await _cleanupEmailEncryptionOperationDirectory(operationDirectory);
    }
  }

  Future<void> saveEmailEncryptionKeyExport({
    required Uint8List archiveBytes,
    required String destinationPath,
    required String normalizedAddress,
  }) async {
    try {
      final normalized = normalizedAddressValue(normalizedAddress);
      if (normalized == null || normalized.isEmpty) {
        throw const EmailEncryptionSaveFailedException();
      }
      _validateEmailEncryptionExportArchiveBytes(
        archiveBytes,
        normalizedAddress: normalized,
        failure: const EmailEncryptionSaveFailedException(),
      );
      final destination = File(destinationPath);
      await destination.writeAsBytes(archiveBytes, flush: true);
      if (!await destination.exists()) {
        throw const EmailEncryptionSaveFailedException();
      }
      _validateEmailEncryptionExportArchiveBytes(
        await destination.readAsBytes(),
        normalizedAddress: normalized,
        failure: const EmailEncryptionSaveFailedException(),
      );
    } on EmailEncryptionKeyException {
      rethrow;
    } on FileSystemException {
      throw const EmailEncryptionSaveFailedException();
    }
  }

  Future<void> completeEmailEncryptionKeyExportAfterPlatformSave({
    required Uint8List archiveBytes,
    required String platformResultPath,
    required String normalizedAddress,
  }) async {
    try {
      if (platformResultPath.trim().isEmpty) {
        throw const EmailEncryptionSaveFailedException();
      }
      final normalized = normalizedAddressValue(normalizedAddress);
      if (normalized == null || normalized.isEmpty) {
        throw const EmailEncryptionSaveFailedException();
      }
      _validateEmailEncryptionExportArchiveBytes(
        archiveBytes,
        normalizedAddress: normalized,
        failure: const EmailEncryptionSaveFailedException(),
      );
    } on EmailEncryptionKeyException {
      rethrow;
    } on FormatException {
      throw const EmailEncryptionSaveFailedException();
    }
  }

  Future<void> cancelEmailEncryptionKeyExport() async {
    final account = await _requireActiveEncryptionAccount();
    await _transport.cancelImex(accountId: account.deltaAccountId);
  }

  Future<void> cleanupEmailEncryptionTempPath(String path) async {
    final normalizedPath = p.normalize(path.trim());
    if (normalizedPath.isEmpty || !p.isAbsolute(normalizedPath)) {
      return;
    }
    if (!await appOwnedTemporaryPathIsChildOf(
      directoryName: emailEncryptionKeyTempDirectoryName,
      candidatePath: normalizedPath,
    )) {
      return;
    }
    final entityType = await FileSystemEntity.type(
      normalizedPath,
      followLinks: false,
    );
    switch (entityType) {
      case FileSystemEntityType.notFound:
        return;
      case FileSystemEntityType.directory:
        await deleteAppOwnedDirectoryTree(
          directory: Directory(normalizedPath),
          expectedPath: normalizedPath,
        );
      case FileSystemEntityType.file:
      case FileSystemEntityType.link:
        await deleteAppOwnedFile(
          file: File(normalizedPath),
          expectedPath: normalizedPath,
        );
      case FileSystemEntityType.pipe:
      case FileSystemEntityType.unixDomainSock:
        return;
    }
  }

  EmailOutgoingEncryptionMode outgoingEncryptionModeForAddress(String address) {
    final normalized = normalizedAddressValue(address);
    if (normalized == null || normalized.isEmpty) {
      return EmailOutgoingEncryptionMode.plaintextNoAutocrypt;
    }
    return _emailEncryptionBetaEnabledByAddress[normalized] == true
        ? EmailOutgoingEncryptionMode.autocryptBeta
        : EmailOutgoingEncryptionMode.plaintextNoAutocrypt;
  }

  void cacheSessionCredentials({
    required String address,
    required String? password,
  }) => _credentialSession.cacheSessionCredentials(
    address: address,
    password: password,
  );

  void clearSessionCredentials() =>
      _credentialSession.clearSessionCredentials();

  Map<String, String> _buildConnectionConfig(String address) =>
      _connectionConfigBuilder(address, _endpointConfig);

  Map<String, String> _buildConfigureAccountOverrides({
    required String address,
    required String password,
  }) {
    final overrides = Map<String, String>.of(_buildConnectionConfig(address));
    overrides[_sendPasswordConfigKey] = password;
    overrides.addAll(EmailDeltaRuntime.requiredCoreConfig);
    overrides[_downloadLimitConfigKey] = _downloadLimitBytes.toString();
    overrides[_mdnsEnabledConfigKey] = _mdnsConfigValue(
      _emailReadReceiptsEnabled,
    );
    overrides[_syncMsgsConfigKey] = '0';
    return overrides;
  }

  bool _hasConnectionOverrides(Map<String, String> connectionOverrides) =>
      _connectionOverrideConfigKeys.any(connectionOverrides.containsKey);

  Future<bool> _isConnectionOverrideApplied({
    required String scope,
    required bool persistCredentials,
  }) async {
    if (_credentialSession.hasEphemeralConnectionOverride(scope)) {
      return true;
    }
    if (!persistCredentials) {
      return false;
    }
    final stored = await _credentialStore.read(
      key: _connectionOverrideKeyForScope(scope),
    );
    return stored == _credentialTrueValue;
  }

  Future<void> _markConnectionOverridesApplied({
    required String scope,
    required bool persistCredentials,
    required Map<String, String> connectionOverrides,
  }) async {
    if (!_hasConnectionOverrides(connectionOverrides)) {
      return;
    }
    _credentialSession.markEphemeralConnectionOverride(scope);
    if (!persistCredentials) {
      return;
    }
    await _credentialStore.write(
      key: _connectionOverrideKeyForScope(scope),
      value: _credentialTrueValue,
    );
  }

  Future<bool> _shouldReconfigureTransport({
    required String scope,
    required int deltaAccountId,
    required Map<String, String> connectionOverrides,
    required bool persistCredentials,
  }) async {
    if (!_hasConnectionOverrides(connectionOverrides)) {
      return false;
    }
    final overridesApplied = await _isConnectionOverrideApplied(
      scope: scope,
      persistCredentials: persistCredentials,
    );
    if (!overridesApplied) {
      return true;
    }
    try {
      for (final key in _connectionOverrideConfigKeys) {
        final expectedValue = connectionOverrides[key];
        final currentValue = await _transport.getCoreConfig(
          key,
          accountId: deltaAccountId,
        );
        final normalizedExpected = _normalizeConnectionConfigValue(
          key: key,
          value: expectedValue,
        );
        final normalizedCurrent = _normalizeConnectionConfigValue(
          key: key,
          value: currentValue,
        );
        if (normalizedExpected == null) {
          if (normalizedCurrent != null) {
            return true;
          }
          continue;
        }
        if (normalizedExpected != normalizedCurrent) {
          return true;
        }
      }
    } on Exception {
      _log.finer(
        'Failed to read email transport overrides for reconfiguration check.',
      );
      return true;
    }
    return false;
  }

  Future<void> _applyConnectionOverridesWithoutPassword({
    required int deltaAccountId,
    required Map<String, String> connectionOverrides,
  }) async {
    if (!_hasConnectionOverrides(connectionOverrides)) {
      return;
    }
    for (final key in _connectionOverrideConfigKeys) {
      final normalizedValue = _normalizeConnectionConfigValue(
        key: key,
        value: connectionOverrides[key],
      );
      await _transport.setCoreConfig(
        key: key,
        value: normalizedValue ?? _connectionOverrideClearedValue,
        accountId: deltaAccountId,
      );
    }
  }

  String? _normalizeConnectionConfigValue({
    required String key,
    required String? value,
  }) {
    if (value == null) {
      return null;
    }
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    if (key == _mailSecurityConfigKey || key == _sendSecurityConfigKey) {
      return switch (trimmed.toLowerCase()) {
        'ssl' || '1' => '1',
        'starttls' || '2' => '2',
        'auto' || '0' => '0',
        'plain' || '3' => '3',
        final value => value,
      };
    }
    if (_isPortConfigKey(key)) {
      final parsed = int.tryParse(trimmed);
      if (parsed == null || parsed <= _portUnsetValue) {
        return null;
      }
      return parsed.toString();
    }
    return trimmed.toLowerCase();
  }

  bool _isPortConfigKey(String key) =>
      key == _mailPortConfigKey || key == _sendPortConfigKey;

  String? get defaultSenderDisplayName {
    final account = activeAccount;
    return account == null ? null : _resolvedSenderDisplayName(account, null);
  }

  EmailAccount? get activeAccount => _credentialSession.activeAccount;

  EmailAccount? get sessionCredentials => _credentialSession.sessionCredentials;

  bool get isSmtpOnly =>
      _endpointConfig.smtpEnabled && !_endpointConfig.xmppEnabled;

  bool get _acceptsRuntimeWork => _runtimePhase == _EmailRuntimePhase.running;

  bool get _blocksRuntimeReentry =>
      _runtimePhase == _EmailRuntimePhase.stopFailed ||
      _runtimePhase == _EmailRuntimePhase.stopping ||
      _runtimePhase == _EmailRuntimePhase.disposing;

  bool get _listenerAttached => _listenerTransport != null;

  bool get _nativeCleanupPending => _pendingNativeCleanup != null;

  bool get _canProcessDeltaWork => _listenerAttached && !_blocksRuntimeReentry;

  bool get _canProcessNetworkTransition =>
      !_nativeCleanupPending &&
      !_blocksRuntimeReentry &&
      hasInMemoryReconnectContext;

  bool get isRunning => _acceptsRuntimeWork;

  bool get foregroundKeepaliveActive =>
      _foregroundKeepaliveEnabled && _foregroundKeepaliveLeaseAcquired;

  bool get hasActiveSession =>
      _credentialSession.hasActiveSession && _provisioningBlockedScope == null;

  bool get hasInMemoryReconnectContext =>
      _credentialSession.hasInMemoryReconnectContext &&
      _provisioningBlockedScope == null;

  Stream<DeltaCoreEvent> get events => _transport.events;

  EmailSyncState get syncState => _syncState;

  Stream<EmailSyncState> get syncStateStream => _syncStateController.stream;

  Stream<EmailSendSuccess> get successfulEmailSendStream =>
      _successfulEmailSendController.stream;

  Stream<ProviderSpamMoveUpdate> get providerSpamMoveStream =>
      _providerSpamMoveController.stream;

  Stream<void> get readyTransitionStream => _readyTransitionController.stream;

  EmailContentPreparationSnapshot get contentPreparationSnapshot =>
      _contentPreparationSnapshot;

  Stream<EmailContentPreparationSnapshot> get contentPreparationStream =>
      _contentPreparationController.stream;

  EmailOriginalContentSnapshot get originalContentSnapshot =>
      _originalContentSnapshot;

  Stream<EmailOriginalContentSnapshot> get originalContentStream =>
      _originalContentController.stream;

  Stream<EmailAuthenticationFailure> get authFailureStream =>
      _authFailureController.stream;

  ExternalEmailAccountsSnapshot get externalAccounts => _externalAccounts;

  Stream<ExternalEmailAccountsSnapshot> get externalAccountsStream =>
      _externalAccountsController.stream;

  List<String> get existingHistoryImportAccounts => [
    for (final p in historyImports.progress)
      if (p.busy) p.source.address,
  ];

  Stream<List<String>> get existingHistoryImportAccountsStream => historyImports
      .updates
      .map((_) => existingHistoryImportAccounts)
      .distinct(listEquals);

  bool get externalEmailSendingAvailable {
    final principalAddress = HostedAccountService.normalizedAccountJid(
      _xmppSelfJidProvider?.call(),
    );
    return principalAddress != null &&
        _externalSendingAvailability(principalAddress) ==
            EmailSendingAvailability.available;
  }

  EmailSendingAvailability _externalSendingAvailability(String principal) {
    if (!HostedAccountService.isHostedAccount(principal)) {
      return EmailSendingAvailability.available;
    }
    final hosted = _hostedAccountService;
    if (hosted == null || hosted.snapshot.accountJid != principal) {
      return EmailSendingAvailability.unavailable;
    }
    return hosted.externalSendingAllowedFor(principal) == false
        ? EmailSendingAvailability.subscriptionRequired
        : EmailSendingAvailability.available;
  }

  EmailSendingAvailability sendingAvailabilityForAddress(String address) =>
      _sendingAvailabilityForAddress(address, checkEntitlement: true);

  EmailSendingAvailability _sendingAvailabilityForAddress(
    String address, {
    required bool checkEntitlement,
  }) {
    final accountAddress = normalizedAddressValue(address);
    final principalAddress = normalizedAddressValue(_activeAccount?.address);
    if (accountAddress == null || principalAddress == null) {
      return EmailSendingAvailability.unavailable;
    }
    if (sameNormalizedAddressValue(accountAddress, principalAddress)) {
      return EmailSendingAvailability.available;
    }
    final account = _externalAccounts.accountFor(accountAddress);
    if (account == null) return EmailSendingAvailability.unavailable;
    if (account.status == ExternalEmailAccountStatus.authenticationRequired) {
      return EmailSendingAvailability.authenticationRequired;
    }
    final principalJid = HostedAccountService.normalizedAccountJid(
      _xmppSelfJidProvider?.call(),
    );
    if (principalJid == null ||
        !sameNormalizedAddressValue(principalJid, principalAddress)) {
      return EmailSendingAvailability.unavailable;
    }
    return checkEntitlement
        ? _externalSendingAvailability(principalJid)
        : EmailSendingAvailability.available;
  }

  bool canSendFromAddress(String address) =>
      sendingAvailabilityForAddress(address) ==
      EmailSendingAvailability.available;

  Future<EmailSendingAvailability> sendingAvailabilityForChat(
    String chatId,
  ) async {
    final principalAddress = normalizedAddressValue(_activeAccount?.address);
    if (principalAddress == null) return EmailSendingAvailability.unavailable;
    final chat = await _storedDirectChat(chatId: chatId);
    if (!chat.defaultTransport.isEmail &&
        !chat.supportsEmailOutboundOverrideForDomain(
          addressDomainPart(principalAddress),
        )) {
      return EmailSendingAvailability.unavailable;
    }
    final accountJid = normalizedAddressValue(chat.accountJid);
    if (accountJid == null) return EmailSendingAvailability.unavailable;
    return sendingAvailabilityForAddress(accountJid);
  }

  Future<bool> canSendInChat(String chatId) async =>
      await sendingAvailabilityForChat(chatId) ==
      EmailSendingAvailability.available;

  Future<void> refreshExternalAccounts() {
    final generation = _credentialSession.generation;
    return _externalAccountQueue.run(() async {
      if (generation != _credentialSession.generation) return;
      await _refreshExternalAccountsSnapshot();
    });
  }

  Future<void> _runExternalAccountManagement(
    Future<void> Function(_ExternalEmailAccountOperation) action, {
    void Function()? onTimeout,
  }) async {
    if (_externalAccountOperation != null) {
      throw ExternalEmailAccountFailure.busy;
    }
    final operation = _ExternalEmailAccountOperation(
      _accountConfigurationTimeout,
    );
    _externalAccountOperation = operation;
    final work = _externalAccountQueue.run(() async {
      try {
        operation.check();
        await action(operation);
      } on EmailServiceStoppingException {
        throw ExternalEmailAccountFailure.unavailable;
      } on SqliteException {
        throw ExternalEmailAccountFailure.storage;
      } on EmailDeltaWorkerRuntimeException {
        throw ExternalEmailAccountFailure.unavailable;
      } on FileSystemException {
        throw ExternalEmailAccountFailure.storage;
      } on PlatformException {
        throw ExternalEmailAccountFailure.storage;
      } finally {
        if (identical(_externalAccountOperation, operation)) {
          _externalAccountOperation = null;
        }
      }
    });
    try {
      await work.timeout(_accountConfigurationTimeout);
    } on TimeoutException {
      onTimeout?.call();
      if (operation.configuration != null) {
        try {
          await _transport.cancelConfiguration();
        } on EmailDeltaWorkerRuntimeException {
          _log.fine(
            'Email worker cancellation request failed; awaiting the account operation.',
          );
        } on DeltaSafeException {
          _log.fine(
            'Native email cancellation request failed; awaiting the account operation.',
          );
        }
      }
      await work;
    }
  }

  Future<void> connectExternalAccount({
    required String address,
    String? correctingAddress,
    required String appPassword,
    ExternalEmailSettings? settings,
    String? outgoingPassword,
    void Function()? onTimeout,
  }) {
    final generation = _credentialSession.generation;
    return _runExternalAccountManagement((operation) async {
      final normalizedAddress = normalizedAddressValue(address);
      if (normalizedAddress == null || !normalizedAddress.isValidEmailAddress) {
        throw ExternalEmailAccountFailure.invalidAddress;
      }
      if (isAxiImAccountAddress(normalizedAddress)) {
        throw ExternalEmailAccountFailure.axiImAddress;
      }
      final password = appPassword;
      if (ExternalEmailProvider.isMicrosoftAddress(normalizedAddress)) {
        throw ExternalEmailAccountFailure.unsupported;
      }
      if (password.isEmpty) {
        throw ExternalEmailAccountFailure.missingPassword;
      }
      final setup = settings ?? const ExternalEmailSettings.unconfigured();
      setup.provider.validateAddress(normalizedAddress);
      setup.configuration(
        password: password,
        outgoingPassword: outgoingPassword,
      );
      await _ensureExternalAccountManagementReady(generation: generation);
      operation.check();
      final principalAddress = _requiredPrincipalAddress();
      if (sameNormalizedAddressValue(principalAddress, normalizedAddress)) {
        throw ExternalEmailAccountFailure.principalAddress;
      }
      final scope = _requireActiveScope();
      await _refreshExternalAccountsSnapshot();
      if (!_externalAccountSessionIsCurrent(
        scope: scope,
        principalAddress: principalAddress,
        generation: generation,
      )) {
        throw ExternalEmailAccountFailure.unavailable;
      }
      if (_externalAccounts.accountFor(normalizedAddress) != null) {
        throw ExternalEmailAccountFailure.duplicate;
      }
      final original =
          correctingAddress != null &&
              !sameNormalizedAddressValue(correctingAddress, normalizedAddress)
          ? await _externalAccountBinding(correctingAddress)
          : null;
      operation.check();
      final transport = _transport;
      var committed = false;
      try {
        final accountId = await _runAccountMutation(() async {
          operation.check();
          final createdAccountId = await transport.createAccount(closed: true);
          if (createdAccountId == DeltaAccountDefaults.legacyId) {
            throw ExternalEmailAccountFailure.unavailable;
          }
          try {
            await _transport.ensureAccountSession(createdAccountId);
            await transport.setCoreConfig(
              key: ExternalEmailProvider.pendingLinkConfigKey,
              value: '1',
              accountId: createdAccountId,
            );
            operation.check();
            await _configureExternalAccount(
              address: normalizedAddress,
              password: password,
              accountId: createdAccountId,
              settings: setup,
              outgoingPassword: outgoingPassword,
              operation: operation,
            );
            await _ensureExistingHistoryImportJournal(
              scope: scope,
              accountId: createdAccountId,
              resetProjection: true,
            );
            if (original != null) {
              await transport.setCoreConfig(
                key: ExternalEmailProvider.correctionSourceConfigKey,
                value: jsonEncode([original.deltaAccountId, original.address]),
                accountId: createdAccountId,
              );
            }
            await transport.setCoreConfig(
              key: ExternalEmailProvider.pendingLinkConfigKey,
              value: '',
              accountId: createdAccountId,
            );
            return createdAccountId;
          } on ExternalEmailAccountFailure {
            await _rollbackExternalDeltaAccount(transport, createdAccountId);
            rethrow;
          } on DeltaSafeException {
            await _rollbackExternalDeltaAccount(transport, createdAccountId);
            rethrow;
          } on EmailDeltaWorkerRuntimeException {
            await _rollbackExternalDeltaAccount(transport, createdAccountId);
            rethrow;
          } on SqliteException {
            await _rollbackExternalDeltaAccount(transport, createdAccountId);
            rethrow;
          } on EmailProvisioningException {
            await _rollbackExternalDeltaAccount(transport, createdAccountId);
            rethrow;
          }
        }, generation: generation);
        if (!_externalAccountSessionIsCurrent(
          generation: generation,
          scope: scope,
          principalAddress: principalAddress,
        )) {
          throw ExternalEmailAccountFailure.unavailable;
        }
        committed = true;
        _externalAuthenticationFailures.remove(normalizedAddress);
        _externalAccountFailures.remove(normalizedAddress);
        await _refreshStartupChatlistSnapshot(accountId: accountId);
        _scheduleExistingHistoryImportForAccount(
          accountId,
          generation: generation,
        );
      } on DeltaSafeException catch (error) {
        throw _externalAccountFailure(error);
      } on EmailProvisioningException {
        throw ExternalEmailAccountFailure.unavailable;
      } finally {
        if (_externalAccountSessionIsCurrent(
          generation: generation,
          scope: scope,
          principalAddress: principalAddress,
        )) {
          try {
            await _refreshExternalAccountsSnapshot();
          } on DeltaSafeException catch (error) {
            if (!committed) rethrow;
            _log.fine('Refresh after linking', error);
          } on EmailDeltaWorkerRuntimeException catch (error) {
            if (!committed) rethrow;
            _log.fine('Refresh after linking', error);
          } on SqliteException catch (error) {
            if (!committed) rethrow;
            _log.fine('Refresh after linking', error);
          } on PlatformException catch (error) {
            if (!committed) rethrow;
            _log.fine('Refresh after linking', error);
          } on FileSystemException catch (error) {
            if (!committed) rethrow;
            _log.fine('Refresh after linking', error);
          } on EmailProvisioningException catch (error) {
            if (!committed) rethrow;
            _log.fine('Refresh after linking', error);
          }
        }
      }
    }, onTimeout: onTimeout);
  }

  Future<void> updateExternalAccountPassword({
    required String address,
    required String appPassword,
    ExternalEmailSettings? settings,
    String? outgoingPassword,
    void Function()? onTimeout,
  }) {
    final generation = _credentialSession.generation;
    return _runExternalAccountManagement((operation) async {
      final normalizedAddress = normalizedAddressValue(address);
      if (normalizedAddress == null || !normalizedAddress.isValidEmailAddress) {
        throw ExternalEmailAccountFailure.invalidAddress;
      }
      final password = appPassword;
      if (ExternalEmailProvider.isMicrosoftAddress(normalizedAddress)) {
        throw ExternalEmailAccountFailure.unsupported;
      }
      if (password.isEmpty) {
        throw ExternalEmailAccountFailure.missingPassword;
      }
      settings?.configuration(
        password: password,
        outgoingPassword: outgoingPassword,
      );
      await _ensureExternalAccountManagementReady(generation: generation);
      operation.check();
      final scope = _requireActiveScope();
      final principalAddress = _requiredPrincipalAddress();
      final binding = await _externalAccountBinding(normalizedAddress);
      final setup =
          settings ?? await _readExternalEmailSettings(binding.deltaAccountId);
      setup.provider.validateAddress(normalizedAddress);
      setup.configuration(
        password: password,
        outgoingPassword: outgoingPassword,
      );
      operation.check();
      Future<void> finishConfiguration() async {
        if (!_externalAccountSessionIsCurrent(
          generation: generation,
          scope: scope,
          principalAddress: principalAddress,
        )) {
          return;
        }
        await _hydrateAccountAddress(
          address: binding.address,
          deltaAccountId: binding.deltaAccountId,
        );
        if (!_externalAccountSessionIsCurrent(
          generation: generation,
          scope: scope,
          principalAddress: principalAddress,
        )) {
          return;
        }
        _externalAuthenticationFailures.remove(binding.address);
        _externalAccountFailures.remove(binding.address);
        final journal = await _readExistingHistoryImportJournal(
          scope: scope,
          accountId: binding.deltaAccountId,
        );
        if (journal != null) {
          _scheduleExistingHistoryImportForAccount(
            binding.deltaAccountId,
            generation: generation,
          );
        }
      }

      try {
        await _runAccountMutation(
          () => _configureExternalAccount(
            address: binding.address,
            password: password,
            accountId: binding.deltaAccountId,
            settings: setup,
            outgoingPassword: outgoingPassword,
            operation: operation,
          ),
          generation: generation,
        );
        if (!_externalAccountSessionIsCurrent(
          generation: generation,
          scope: scope,
          principalAddress: principalAddress,
        )) {
          throw ExternalEmailAccountFailure.unavailable;
        }
        await finishConfiguration();
      } on DeltaSafeException catch (error) {
        throw _externalAccountFailure(error);
      } on EmailProvisioningException {
        throw ExternalEmailAccountFailure.unavailable;
      } finally {
        if (_externalAccountSessionIsCurrent(
          generation: generation,
          scope: scope,
          principalAddress: principalAddress,
        )) {
          await _refreshExternalAccountsSnapshot();
        }
      }
    }, onTimeout: onTimeout);
  }

  Future<String?> readExternalAccountSenderName(String address) async {
    final generation = _credentialSession.generation;
    try {
      final binding = await _externalSenderNameBinding(address, generation);
      final name = await _readSenderDisplayName(binding.deltaAccountId);
      _requireLocalSenderNameSession(generation);
      return name;
    } on SqliteException {
      throw ExternalEmailAccountFailure.storage;
    } on DeltaSafeException catch (error) {
      throw _externalAccountFailure(error);
    } on EmailDeltaWorkerRuntimeException {
      throw ExternalEmailAccountFailure.unavailable;
    }
  }

  Future<String?> _readSenderDisplayName(int accountId) async {
    final name = await _transport.getSenderDisplayName(accountId: accountId);
    return sanitizeEmailSenderDisplayName(name);
  }

  void _requireLocalSenderNameSession(int generation) {
    if (generation != _credentialSession.generation ||
        !hasActiveSession ||
        _nativeCleanupPending ||
        _blocksRuntimeReentry) {
      throw ExternalEmailAccountFailure.unavailable;
    }
  }

  Future<_EmailAccountBinding> _externalSenderNameBinding(
    String address,
    int generation,
  ) async {
    _requireLocalSenderNameSession(generation);
    final _EmailAccountBinding binding;
    try {
      binding = await _externalAccountBinding(address);
    } on DriftRemoteException catch (error) {
      if (error.remoteCause is! SqliteException) rethrow;
      throw ExternalEmailAccountFailure.storage;
    }
    if (!await _transport.isConfigured(accountId: binding.deltaAccountId)) {
      throw ExternalEmailAccountFailure.unavailable;
    }
    _requireLocalSenderNameSession(generation);
    return binding;
  }

  Future<void> updateExternalAccountSenderName({
    required String address,
    required String? displayName,
    void Function()? onTimeout,
  }) {
    final generation = _credentialSession.generation;
    return _runExternalAccountManagement((operation) async {
      final normalizedAddress = normalizedAddressValue(address);
      if (normalizedAddress == null || !normalizedAddress.isValidEmailAddress) {
        throw ExternalEmailAccountFailure.invalidAddress;
      }
      final name = sanitizeEmailSenderDisplayName(displayName);
      if (displayName != null &&
          (name == null || !isEmailSenderDisplayNameWithinLimit(displayName))) {
        throw ExternalEmailAccountFailure.invalidSettings;
      }
      try {
        final binding = await _externalSenderNameBinding(
          normalizedAddress,
          generation,
        );
        final accountId = binding.deltaAccountId;
        _requireLocalSenderNameSession(generation);
        operation.check();
        await _transport.setCoreConfig(
          key: _senderDisplayNameConfigKey,
          value: name ?? '',
          accountId: accountId,
        );
        final saved = await _readSenderDisplayName(accountId);
        _requireLocalSenderNameSession(generation);
        if (saved != name) {
          throw ExternalEmailAccountFailure.storage;
        }
      } on DeltaSafeException catch (error) {
        throw _externalAccountFailure(error);
      }
    }, onTimeout: onTimeout);
  }

  Future<void> removeExternalAccount(
    String address, {
    void Function()? onTimeout,
  }) {
    final generation = _credentialSession.generation;
    return _runExternalAccountManagement((operation) async {
      await _ensureExternalAccountManagementReady(generation: generation);
      final normalizedAddress = normalizedAddressValue(address);
      if (normalizedAddress == null) {
        throw ExternalEmailAccountFailure.invalidAddress;
      }
      final scope = _requireActiveScope();
      final principalAddress = _requiredPrincipalAddress();
      final binding = await _externalAccountBinding(normalizedAddress);
      if (!_externalAccountSessionIsCurrent(
        scope: scope,
        principalAddress: principalAddress,
        generation: generation,
      )) {
        throw ExternalEmailAccountFailure.unavailable;
      }
      _cancelExistingHistoryImportForAccount(
        accountId: binding.deltaAccountId,
        address: binding.address,
      );
      try {
        await _runAccountMutation(() async {
          await _pendingAppDatabaseOperations();
          await _preserveExternalAccountAttachments(
            deltaAccountId: binding.deltaAccountId,
          );
          operation.check();
          if (!await _transport.removeAccount(binding.deltaAccountId)) {
            throw ExternalEmailAccountFailure.unavailable;
          }
          final db = await _databaseBuilder();
          await db.deleteEmailChatAccountsForAccount(binding.deltaAccountId);
          await _deleteExistingHistoryImportJournal(
            scope: scope,
            accountId: binding.deltaAccountId,
          );
          _notificationQueue.dropForAccount(binding.deltaAccountId);
          _deltaEventConsumers.remove(binding.deltaAccountId);
          _pendingSubmissionRecords.removeWhere(
            (_, record) => record.accountId == binding.deltaAccountId,
          );
          _pendingExistingHistoryImportAccountIds.remove(
            binding.deltaAccountId,
          );

          _externalAuthenticationFailures.remove(binding.address);
          _externalAccountFailures.remove(binding.address);
        }, generation: generation);
      } on FileSystemException {
        throw ExternalEmailAccountFailure.unavailable;
      } on MissingPluginException {
        throw ExternalEmailAccountFailure.unavailable;
      } on PlatformException {
        throw ExternalEmailAccountFailure.unavailable;
      } on DeltaSafeException {
        throw ExternalEmailAccountFailure.unavailable;
      } on EmailProvisioningException {
        throw ExternalEmailAccountFailure.unavailable;
      } finally {
        if (_externalAccountSessionIsCurrent(
          generation: generation,
          scope: scope,
          principalAddress: principalAddress,
        )) {
          await _refreshExternalAccountsSnapshot();
        }
      }
    }, onTimeout: onTimeout);
  }

  Future<T> _runAccountMutation<T>(
    Future<T> Function() operation, {
    required int generation,
  }) async {
    if (generation != _credentialSession.generation ||
        _nativeCleanupPending ||
        _blocksRuntimeReentry) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    final scope = _requireActiveScope();
    final principalAddress = _requiredPrincipalAddress();
    final restoreForegroundKeepalive = _foregroundKeepaliveEnabled;
    final transport = _transport;
    bool isCurrent() =>
        identical(transport, _transport) &&
        _externalAccountSessionIsCurrent(
          generation: generation,
          scope: scope,
          principalAddress: principalAddress,
        );
    Future<void> restoreRuntime() async {
      if (!isCurrent()) {
        return;
      }
      if (_runtimePhase == _EmailRuntimePhase.stopped) {
        await start();
      }
      if (restoreForegroundKeepalive && _acceptsRuntimeWork && isCurrent()) {
        await setForegroundKeepalive(true);
      }
    }

    Future<void>? timedOutConfiguration;
    try {
      await stop();
      if (!_externalAccountSessionIsCurrent(
            generation: generation,
            scope: scope,
            principalAddress: principalAddress,
          ) ||
          _runtimePhase != _EmailRuntimePhase.stopped) {
        throw const EmailProvisioningAccountUnavailableException();
      }
      return await operation();
    } on DeltaConfigurationTimeoutException {
      timedOutConfiguration = transport.waitForConfigurationCompletion();
      rethrow;
    } finally {
      final completion = timedOutConfiguration;
      if (completion != null) {
        final restore = fireAndForget(() async {
          try {
            await completion;
          } on DeltaSafeException catch (error, stackTrace) {
            _log.fine('Delayed email configuration failed.', error, stackTrace);
          } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
            _log.fine(
              'Delayed email worker configuration failed.',
              error,
              stackTrace,
            );
          } finally {
            await transport.waitForConfigurationCompletion();
            await restoreRuntime();
            if (isCurrent() && _acceptsRuntimeWork) {
              await _refreshExternalAccountsSnapshot();
            }
          }
        }, operationName: 'EmailService.resumeAfterConfigurationTimeout');
        _accountMutationRestore = restore;
        unawaited(
          restore.whenComplete(() {
            if (identical(_accountMutationRestore, restore)) {
              _accountMutationRestore = null;
            }
          }),
        );
      } else {
        await restoreRuntime();
      }
    }
  }

  bool _externalAccountSessionIsCurrent({
    required String scope,
    required String principalAddress,
    required int generation,
  }) {
    return generation == _credentialSession.generation &&
        hasActiveSession &&
        _activeCredentialScope == scope &&
        sameNormalizedAddressValue(_activeAccount?.address, principalAddress) &&
        !_nativeCleanupPending &&
        _runtimePhase != _EmailRuntimePhase.disposing;
  }

  Future<void> _preserveExternalAccountAttachments({
    required int deltaAccountId,
  }) async {
    final db = await _databaseBuilder();
    final metadataItems = await db.getFileMetadataReferencedByDeltaAccount(
      deltaAccountId,
    );
    if (metadataItems.isEmpty) {
      return;
    }
    final attachmentRoot = await appOwnedAttachmentRootDirectory();
    final destinationDirectory = await appOwnedAttachmentStorageDirectory(
      normalizeAttachmentStoragePrefix(_requireActiveScope()),
      childDirectoryName: retainedEmailAttachmentDirectoryName,
    );
    for (final metadata in metadataItems) {
      final sourcePath = metadata.path?.trim();
      if (sourcePath == null || sourcePath.isEmpty) {
        continue;
      }
      final source = File(sourcePath);
      if (!await source.exists() ||
          appOwnedPathIsChildOf(
            rootPath: attachmentRoot.path,
            candidatePath: source.path,
          )) {
        continue;
      }
      final destination = File(
        p.join(
          destinationDirectory.path,
          crypto.sha256.convert(utf8.encode(metadata.id)).toString(),
        ),
      );
      await source.copy(destination.path);
      await db.saveFileMetadata(metadata.withLocalPath(destination.path));
    }
  }

  Future<void> _configureExternalAccount({
    required String address,
    required String password,
    required int accountId,
    required ExternalEmailSettings settings,
    required _ExternalEmailAccountOperation operation,
    String? outgoingPassword,
  }) async {
    operation.check();
    final configuration = settings.configuration(
      password: password,
      outgoingPassword: outgoingPassword,
    );
    final previousConfiguration = <String, String?>{};
    if (await _transport.isConfigured(accountId: accountId)) {
      for (final key in ['mail_pw', ...configuration.keys]) {
        previousConfiguration[key] = await _transport.getCoreConfig(
          key,
          accountId: accountId,
        );
      }
    }
    operation.check();
    _transport.hydrateAccountAddress(address: address, accountId: accountId);
    await _prepareAccountConfiguration(
      _EmailAccountBinding(address: address, deltaAccountId: accountId),
    );
    operation.check();
    final completion = _transport.configureAccount(
      address: address,
      password: password,
      additional: {
        ..._buildExternalConfigureAccountOverrides(password),
        ...configuration,
      },
      accountId: accountId,
      waitForNativeCompletion: true,
    );
    operation.configuration = completion;
    try {
      try {
        await completion;
      } finally {
        await _transport.waitForConfigurationCompletion();
        operation.configuration = null;
      }
    } on DeltaSafeException catch (error) {
      for (final entry in previousConfiguration.entries) {
        await _transport.setCoreConfig(
          key: entry.key,
          value: switch (entry.value) {
            null => _connectionOverrideClearedValue,
            final value => value,
          },
          accountId: accountId,
        );
      }
      const nativeCancellationMessages = {'Canceled', 'Error:\n\n“Canceled”'};
      if (error is DeltaOperationException &&
          nativeCancellationMessages.contains(error.message) &&
          operation.elapsed.elapsed >= operation.timeout) {
        throw ExternalEmailAccountFailure.timeout;
      }
      rethrow;
    }
    for (final entry in {
      ExternalEmailProvider.configKey: settings.provider.name,
      ExternalEmailProvider.modeConfigKey: settings.mode.name,
      ExternalEmailProvider.sharedCredentialsConfigKey:
          settings.sharedCredentials ? '1' : '0',
    }.entries) {
      await _transport.setCoreConfig(
        key: entry.key,
        value: entry.value,
        accountId: accountId,
      );
    }
    await _hydrateAccountAddress(address: address, deltaAccountId: accountId);
  }

  Future<ExternalEmailSettings> _readExternalEmailSettings(
    int accountId,
  ) async {
    Future<String?> read(String key) =>
        _transport.getCoreConfig(key, accountId: accountId);
    final provider = ExternalEmailProvider.fromStored(
      await read(ExternalEmailProvider.configKey),
    );
    final mode = await read(ExternalEmailProvider.modeConfigKey);
    Future<EmailServerSettings?> server(String prefix) async {
      final host = await read('${prefix}_server');
      final port = int.tryParse(await read('${prefix}_port') ?? '');
      final username = await read('${prefix}_user');
      if (host == null || port == null || username == null) return null;
      final EmailServerSecurity security;
      try {
        security = EmailServerSecurity.fromStored(
          await read('${prefix}_security'),
        );
      } on ExternalEmailAccountFailure {
        return null;
      }
      return EmailServerSettings(
        host: host,
        port: port,
        security: security,
        username: username,
      );
    }

    return ExternalEmailSettings(
      provider: provider,
      mode: mode == ExternalEmailSetupMode.preset.name
          ? ExternalEmailSetupMode.preset
          : ExternalEmailSetupMode.manual,
      incoming: await server('mail'),
      outgoing: await server('send'),
      sharedCredentials:
          await read(ExternalEmailProvider.sharedCredentialsConfigKey) != '0',
    );
  }

  Future<void> _rollbackExternalDeltaAccount(
    EmailDeltaRuntime transport,
    int accountId,
  ) async {
    if (!await transport.removeAccount(accountId)) {
      throw const DeltaOperationException(
        'Could not remove the account allocated by the failed email link.',
      );
    }
  }

  Future<_EmailAccountBinding> _externalAccountBinding(String address) async {
    final principalAddress = _requiredPrincipalAddress();
    if (sameNormalizedAddressValue(principalAddress, address)) {
      throw ExternalEmailAccountFailure.principalAddress;
    }
    try {
      return await _accountBindingForAddress(address);
    } on EmailProvisioningException {
      throw ExternalEmailAccountFailure.unavailable;
    }
  }

  Future<void> _ensureExternalAccountManagementReady({
    required int generation,
  }) async {
    if (generation != _credentialSession.generation) {
      throw ExternalEmailAccountFailure.unavailable;
    }
    if (_provisioningBlockedScope != null) {
      throw ExternalEmailAccountFailure.initialization;
    }
    if (kEnableDemoChats ||
        normalizedAddressValue(_activeAccount?.address) == null) {
      throw ExternalEmailAccountFailure.unavailable;
    }
    try {
      await _ensureReady();
      if (generation != _credentialSession.generation) {
        throw ExternalEmailAccountFailure.unavailable;
      }
    } on EmailProvisioningInitializationException {
      throw ExternalEmailAccountFailure.initialization;
    } on DeltaSafeException catch (error) {
      throw _externalAccountFailure(error);
    } on EmailProvisioningException {
      throw ExternalEmailAccountFailure.unavailable;
    }
  }

  String _requiredPrincipalAddress() {
    final address = normalizedAddressValue(_activeAccount?.address);
    if (address == null || address.isDeltaPlaceholderJid) {
      throw ExternalEmailAccountFailure.unavailable;
    }
    return address;
  }

  ExternalEmailAccountFailure _externalAccountFailure(
    DeltaSafeException error,
  ) {
    if (error is DeltaAllocationException) {
      return ExternalEmailAccountFailure.initialization;
    }
    if (error is DeltaConfigurationTimeoutException) {
      return ExternalEmailAccountFailure.timeout;
    }
    if (error is DeltaTransportSecurityException) {
      return ExternalEmailAccountFailure.certificate;
    }
    if (error is DeltaOperationException &&
        error.authenticationEvidence?.outcome ==
            DeltaAuthenticationOutcome.rejected) {
      return ExternalEmailAccountFailure.authentication;
    }
    return _externalConnectionFailure(error.message);
  }

  ExternalEmailAccountFailure _externalConnectionFailure(
    String message, {
    DeltaChatErrorCode? code,
  }) {
    final text = message.toLowerCase();
    if (text.contains('certificate') ||
        text.contains('unknown issuer') ||
        text.contains('tls handshake')) {
      return ExternalEmailAccountFailure.certificate;
    }
    if (text.contains('no space left') ||
        text.contains('disk full') ||
        text.contains('disk is full') ||
        text.contains('database is locked')) {
      return ExternalEmailAccountFailure.storage;
    }
    if (text.contains('timed out') || text.contains('timeout')) {
      return ExternalEmailAccountFailure.timeout;
    }
    if (code == DeltaChatErrorCode.network ||
        text.contains('dns') ||
        text.contains('could not resolve') ||
        text.contains('failed to lookup') ||
        text.contains('name or service not known') ||
        text.contains('connection refused') ||
        text.contains('network') ||
        text.contains('unreachable')) {
      return ExternalEmailAccountFailure.network;
    }
    return ExternalEmailAccountFailure.configuration;
  }

  Map<String, String> _buildExternalConfigureAccountOverrides(
    String password,
  ) => <String, String>{
    _sendPasswordConfigKey: password,
    _showEmailsConfigKey: _showEmailsAllValue,
    ...EmailDeltaRuntime.requiredCoreConfig,
    _downloadLimitConfigKey: _downloadLimitBytes.toString(),
    _mdnsEnabledConfigKey: _mdnsConfigValue(_emailReadReceiptsEnabled),
    _syncMsgsConfigKey: '0',
  };

  Future<String?> _finishExternalAddressCorrection(
    int accountId,
    String address,
    bool Function() current,
  ) async {
    final raw = await _transport.getCoreConfig(
      ExternalEmailProvider.correctionSourceConfigKey,
      accountId: accountId,
    );
    if (raw == null || raw.isEmpty || !current()) return null;
    final value = jsonDecode(raw);
    if (value case [final int oldId, final String oldAddress]) {
      if (oldId == accountId ||
          oldId == principalDeltaAccountId ||
          validatedEmailAddress(oldAddress) != oldAddress ||
          oldAddress == address) {
        return null;
      }
      if (!(await _transport.accountIds()).contains(oldId) || !current()) {
        return null;
      }
      if (await _validatedDeltaAccountAddress(oldId) != oldAddress ||
          await _transport.isConfigured(accountId: oldId) ||
          (await _transport.getCoreConfig(
                'configured_addr',
                accountId: oldId,
              ))?.isNotEmpty ==
              true ||
          await (await _databaseBuilder()).hasAccountConversations(
            oldAddress,
            MessageTransport.email,
          ) ||
          (await _transport.messageIdsAfter(
            afterId: 0,
            limit: 1,
            accountId: oldId,
          )).isNotEmpty ||
          !current()) {
        return null;
      }
      await _transport.setCoreConfig(
        key: ExternalEmailProvider.correctedLinkConfigKey,
        value: address,
        accountId: oldId,
      );
      if (current()) {
        await _transport.setCoreConfig(
          key: ExternalEmailProvider.correctionSourceConfigKey,
          value: '',
          accountId: accountId,
        );
      }
      return oldAddress;
    }
    throw const FormatException('Invalid address correction reference');
  }

  Future<void> _refreshExternalAccountsSnapshot() async {
    if (_databasePrefix == null || _databasePassphrase == null) {
      _externalAuthenticationFailures.clear();
      _externalAccounts = ExternalEmailAccountsSnapshot.empty;
      _publishExternalAccounts();
      return;
    }
    if (_blocksRuntimeReentry) return;
    final generation = _credentialSession.generation;
    final scope = _requireActiveScope();
    final principalAddress = _requiredPrincipalAddress();
    bool isCurrent() => _externalAccountSessionIsCurrent(
      scope: scope,
      principalAddress: principalAddress,
      generation: generation,
    );
    final principalJid = validatedBareAddress(_xmppSelfJidProvider?.call());
    final verifiedAddresses = <String>{};
    final coreAddresses = <String>{};
    final retired = <String>{};
    final settingsByAddress = <String, ExternalEmailSettings>{};
    final statusByAddress = <String, ExternalEmailAccountStatus>{};
    final requiringAuthentication = <String>{};
    final pendingImports = <int>[];
    for (final accountId in _usableDeltaAccountIds(
      await _transport.accountIds(),
    )) {
      if (!isCurrent()) return;
      await _runLinkedAccountFailureIsolated(
        accountId: accountId,
        operation: 'refresh external email account status',
        body: () async {
          if (await _transport.getCoreConfig(
                ExternalEmailProvider.pendingLinkConfigKey,
                accountId: accountId,
              ) ==
              '1') {
            return;
          }
          if ((await _transport.getCoreConfig(
                ExternalEmailProvider.correctedLinkConfigKey,
                accountId: accountId,
              ))?.isNotEmpty ==
              true) {
            return;
          }
          final address = await _validatedDeltaAccountAddress(accountId);
          if (!isCurrent()) return;
          final configured = await _transport.isConfigured(
            accountId: accountId,
          );
          if (!isCurrent()) return;
          if (configured) {
            verifiedAddresses.add(address);
            if (!_initialInboxImports.containsKey(accountId) &&
                !_pendingExistingHistoryImportAccountIds.contains(accountId) &&
                await _readExistingHistoryImportJournal(
                      scope: scope,
                      accountId: accountId,
                    ) !=
                    null) {
              pendingImports.add(accountId);
            }
          }
          if (sameNormalizedAddressValue(address, principalAddress)) return;
          if (configured) {
            try {
              final old = await _finishExternalAddressCorrection(
                accountId,
                address,
                isCurrent,
              );
              if (old != null) retired.add(old);
            } on DeltaSafeException catch (error) {
              _log.fine('Address correction pending', error);
            } on EmailDeltaWorkerRuntimeException catch (error) {
              _log.fine('Address correction pending', error);
            } on EmailProvisioningException catch (error) {
              _log.fine('Address correction pending', error);
            } on SqliteException catch (error) {
              _log.fine('Address correction pending', error);
            }
          }
          settingsByAddress[address] = await _readExternalEmailSettings(
            accountId,
          );
          final connectivity = await _transport.connectivity(
            accountId: accountId,
          );
          if (connectivity != null && connectivity >= _connectivityWorkingMin) {
            _externalAccountFailures.remove(address);
          }
          statusByAddress[address] =
              _externalAccountFailures.containsKey(address)
              ? ExternalEmailAccountStatus.error
              : switch (connectivity) {
                  final int value when value >= _connectivityWorkingMin =>
                    ExternalEmailAccountStatus.connected,
                  final int value when value >= _connectivityConnectingMin =>
                    ExternalEmailAccountStatus.connecting,
                  final int value when value > 0 =>
                    ExternalEmailAccountStatus.offline,
                  _ => ExternalEmailAccountStatus.configured,
                };
          coreAddresses.add(address);
          if (!configured) requiringAuthentication.add(address);
        },
      );
    }
    if (!isCurrent()) return;
    coreAddresses.removeAll(retired);
    if (principalJid != null &&
        principalJid == validatedBareAddress(_xmppSelfJidProvider?.call())) {
      onLinkedSenderAddressesChanged?.call(
        principalJid,
        MessageTransport.email,
        verifiedAddresses..removeAll(retired),
      );
    }
    for (final address in requiringAuthentication) {
      _externalAuthenticationFailures.putIfAbsent(
        address,
        () => ExternalEmailAccountFailure.missingPassword,
      );
    }
    _externalAuthenticationFailures.removeWhere(
      (address, _) => retired.contains(address),
    );
    _externalAccountFailures.removeWhere(
      (address, _) => !coreAddresses.contains(address),
    );
    for (final accountId in pendingImports) {
      _scheduleExistingHistoryImportForAccount(
        accountId,
        generation: generation,
      );
    }
    final summaries =
        coreAddresses
            .map(
              (address) => ExternalEmailAccountSummary(
                address: address,
                settings: settingsByAddress[address]!,
                connectionFailure:
                    _externalAuthenticationFailures[address] ??
                    _externalAccountFailures[address],
                status: _externalAuthenticationFailures.containsKey(address)
                    ? ExternalEmailAccountStatus.authenticationRequired
                    : statusByAddress[address]!,
              ),
            )
            .toList()
          ..sort((left, right) => left.address.compareTo(right.address));
    final accountSetChanged = !setEquals(
      coreAddresses,
      _externalAccounts.accounts.map((account) => account.address).toSet(),
    );
    _externalAccounts = ExternalEmailAccountsSnapshot(summaries);
    _publishExternalAccounts();
    if (accountSetChanged) await _reconcileEmailBlocklistCoreState();
  }

  void _publishExternalAccounts() {
    if (!_externalAccountsController.isClosed) {
      _externalAccountsController.add(_externalAccounts);
    }
  }

  String? get _databasePrefix => _credentialSession.databasePrefix;

  String? get _databasePassphrase => _credentialSession.databasePassphrase;

  EmailAccount? get _activeAccount => _credentialSession.activeAccount;

  set _activeAccount(EmailAccount? value) {
    _credentialSession.activeAccount = value;
  }

  String? get _activeCredentialScope =>
      _credentialSession.activeCredentialScope;

  set _activeCredentialScope(String? value) {
    _credentialSession.activeCredentialScope = value;
  }

  Future<void>? _bootstrapFutureForScope(String scope) =>
      _credentialSession.scopeState(scope).bootstrapFuture;

  void _setBootstrapFutureForScope(String scope, Future<void>? value) {
    _credentialSession.scopeState(scope).bootstrapFuture = value;
  }

  int _bootstrapOperationIdForScope(String scope) =>
      _credentialSession.scopeState(scope).bootstrapOperationId;

  int _nextBootstrapOperationIdForScope(String scope) {
    final scopeState = _credentialSession.scopeState(scope);
    scopeState.bootstrapOperationId += 1;
    return scopeState.bootstrapOperationId;
  }

  Future<bool> canReconnectConfiguredSession({required String jid}) async {
    final initialGeneration = _credentialSession.generation;
    await _reconnectRestartQueue.pending;
    if (initialGeneration != _credentialSession.generation ||
        _nativeCleanupPending ||
        _blocksRuntimeReentry) {
      return false;
    }
    if (!hasActiveSession) {
      return false;
    }
    final scope = _scopeForJid(jid);
    final generation = _credentialSession.generation;
    if (scope.isEmpty ||
        _activeCredentialScope != scope ||
        !sameNormalizedAddressValue(_activeAccount?.address, jid)) {
      return false;
    }
    try {
      final account = await _accountBindingForScope(scope: scope);
      if (_credentialSession.generation != generation) return false;
      return await _transport.isConfigured(accountId: account.deltaAccountId) &&
          _credentialSession.generation == generation;
    } on Exception {
      return false;
    }
  }

  Future<EmailAccount?> currentAccount(String jid) async {
    return _accountForScope(_scopeForJid(jid));
  }

  Future<bool> setSenderDisplayName(String? displayName) async {
    if (!hasActiveSession || !isRunning) {
      return false;
    }
    final account = activeAccount;
    final deltaAccountId = principalDeltaAccountId;
    if (account == null ||
        deltaAccountId == null ||
        deltaAccountId == DeltaAccountDefaults.legacyId) {
      return false;
    }
    final normalized = _resolvedSenderDisplayName(account, displayName);
    if (normalized == null) {
      return false;
    }
    final generation = _credentialSession.generation;
    final transport = _transport;
    try {
      await _guardDeltaOperation(
        operation: 'set email sender display name',
        body: () => transport.setCoreConfig(
          key: _senderDisplayNameConfigKey,
          value: normalized,
          accountId: deltaAccountId,
        ),
      );
      return generation == _credentialSession.generation &&
          identical(transport, _transport) &&
          principalDeltaAccountId == deltaAccountId &&
          sameNormalizedAddressValue(activeAccount?.address, account.address);
    } on EmailServiceStoppingException catch (error, stackTrace) {
      _log.fine(
        'Email sender display name was not applied.',
        error,
        stackTrace,
      );
      return false;
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      _log.fine(
        'Email sender display name was not applied.',
        error,
        stackTrace,
      );
      return false;
    } on DeltaChatException catch (error, stackTrace) {
      _log.fine(
        'Email sender display name was not applied.',
        error,
        stackTrace,
      );
      return false;
    }
  }

  Future<bool?> isSenderDisplayNameApplied(String? displayName) async {
    if (!hasActiveSession || !isRunning) {
      return null;
    }
    final account = activeAccount;
    final deltaAccountId = principalDeltaAccountId;
    if (account == null ||
        deltaAccountId == null ||
        deltaAccountId == DeltaAccountDefaults.legacyId) {
      return null;
    }
    final expectedDisplayName = _resolvedSenderDisplayName(
      account,
      displayName,
    );
    if (expectedDisplayName == null) {
      return null;
    }
    final generation = _credentialSession.generation;
    final transport = _transport;
    try {
      final appliedDisplayName = await _guardDeltaOperation(
        operation: 'read email sender display name',
        body: () => transport.getSenderDisplayName(accountId: deltaAccountId),
      );
      if (!hasActiveSession ||
          !isRunning ||
          generation != _credentialSession.generation ||
          !identical(transport, _transport) ||
          principalDeltaAccountId != deltaAccountId ||
          !sameNormalizedAddressValue(
            activeAccount?.address,
            account.address,
          )) {
        return null;
      }
      return appliedDisplayName == expectedDisplayName;
    } on EmailServiceStoppingException catch (error, stackTrace) {
      _log.fine(
        'Email sender display name could not be verified.',
        error,
        stackTrace,
      );
      return null;
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      _log.fine(
        'Email sender display name could not be verified.',
        error,
        stackTrace,
      );
      return null;
    } on DeltaChatException catch (error, stackTrace) {
      _log.fine(
        'Email sender display name could not be verified.',
        error,
        stackTrace,
      );
      return null;
    }
  }

  String? _resolvedSenderDisplayName(
    EmailAccount account,
    String? displayName,
  ) {
    return sanitizeEmailSenderDisplayName(
      displayName ?? _displayNameForAddress(account.address),
    );
  }

  Future<EmailAccount?> _accountForScope(String scope) async {
    final activeAccount = _accountForActiveScope(scope);
    if (activeAccount != null) {
      return activeAccount;
    }
    final String? address = await _credentialStore.read(
      key: _addressKeyForScope(scope),
    );
    final String? password = await _credentialStore.read(
      key: _passwordKeyForScope(scope),
    );
    if (address == null ||
        address.isEmpty ||
        password == null ||
        password.isEmpty) {
      return null;
    }
    return EmailAccount(address: address, password: password);
  }

  EmailAccount? _accountForActiveScope(String scope) {
    if (_activeCredentialScope != scope) {
      return null;
    }
    final activeAccount = _activeAccount;
    if (activeAccount != null && activeAccount.password.isNotEmpty) {
      return activeAccount;
    }
    final sessionAccount = sessionCredentials;
    if (sessionAccount == null || sessionAccount.password.isEmpty) {
      return null;
    }
    if (_scopeForJid(sessionAccount.address) != scope) {
      return null;
    }
    return sessionAccount;
  }

  final AsyncQueue _provisioningQueue = AsyncQueue();
  ({String scope, Future<void> completion})? _deferredSetup;
  _EmailSetupRequest? _unfinishedSetup;
  Future<void>? _accountMutationRestore;

  void registerDeferredSetup({
    required String jid,
    required Future<void> completion,
  }) {
    _deferredSetup = (scope: _scopeForJid(jid), completion: completion);
  }

  Future<bool> retryUnfinishedSetup({required String jid}) {
    final generation = _credentialSession.generation;
    final epoch = _xmppSessionEpochProvider?.call();
    return _provisioningQueue.run(() async {
      final setup = _unfinishedSetup;
      if (setup == null ||
          generation != _credentialSession.generation ||
          epoch != _xmppSessionEpochProvider?.call() ||
          (_xmppSelfJidProvider != null &&
              !sameNormalizedAddressValue(_xmppSelfJidProvider.call(), jid)) ||
          !sameNormalizedAddressValue(setup.jid, jid)) {
        return false;
      }
      await _provisionAccount(setup, generation);
      return true;
    });
  }

  Future<EmailAccount> ensureProvisioned({
    required String databasePrefix,
    required String databasePassphrase,
    required String jid,
    String? passwordOverride,
    String? addressOverride,
    bool persistCredentials = true,
  }) async {
    final generation = _credentialSession.generation;
    final request = _EmailSetupRequest(
      jid: jid,
      databasePrefix: databasePrefix,
      databasePassphrase: databasePassphrase,
      passwordOverride: passwordOverride,
      addressOverride: addressOverride,
      persistCredentials: persistCredentials,
    );
    return _provisioningQueue.run(() => _provisionAccount(request, generation));
  }

  Future<EmailAccount> _provisionAccount(
    _EmailSetupRequest request,
    int generation,
  ) async {
    if (generation != _credentialSession.generation ||
        _blocksRuntimeReentry ||
        _accountMutationRestore != null) {
      throw const EmailServiceStoppingException();
    }
    final jid = request.jid;
    final wasRunning = isRunning;
    final hadActiveSession = hasActiveSession;
    final previousAccount = activeAccount;
    final previousDeltaAccountId = principalDeltaAccountId;
    final traceId = _nextTraceId('email.ensureProvisioned');
    final stopwatch = Stopwatch()..start();
    _traceEmailOperation(
      'email.ensureProvisioned',
      'start',
      id: traceId,
      fields: <String, Object?>{
        'jid': jid,
        'runtime': _runtimePhase.name,
        'hasSession': hasActiveSession,
        'activeScope': _activeCredentialScope,
        'persistCredentials': request.persistCredentials,
        'hasPasswordOverride': request.passwordOverride?.isNotEmpty == true,
        'hasAddressOverride': request.addressOverride?.isNotEmpty == true,
        'pendingCleanup': _pendingNativeCleanup != null,
        'caller': _traceCaller(StackTrace.current),
      },
    );
    if (!hasActiveSession || !isRunning) {
      _updateSyncState(
        EmailSyncState.recovering(_l10n.emailSyncMessageConnecting),
      );
    }
    try {
      final account = await _ensureProvisioned(
        databasePrefix: request.databasePrefix,
        databasePassphrase: request.databasePassphrase,
        jid: jid,
        passwordOverride: request.passwordOverride,
        addressOverride: request.addressOverride,
        persistCredentials: request.persistCredentials,
        traceId: traceId,
        traceStopwatch: stopwatch,
      );
      if (generation != _credentialSession.generation) {
        throw const EmailServiceStoppingException();
      }
      if (!wasRunning ||
          previousDeltaAccountId != principalDeltaAccountId ||
          previousAccount == null ||
          !sameNormalizedAddressValue(
            previousAccount.address,
            account.address,
          )) {
        _readyTransitionController.add(null);
      }
      _traceEmailOperation(
        'email.ensureProvisioned',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'result': 'completed',
          'elapsedMs': stopwatch.elapsedMilliseconds,
          'activeScope': _activeCredentialScope,
          'runtime': _runtimePhase.name,
        },
      );
      _unfinishedSetup = null;
      return account;
    } on EmailDeltaStorageRelocationException catch (error, stackTrace) {
      if (generation == _credentialSession.generation) {
        if (!hadActiveSession) _unfinishedSetup = request;
        _updateSyncState(EmailSyncState.error(_l10n.emailInitializationError));
      }
      _log.warning(
        'Email storage relocation validation failed.',
        error,
        stackTrace,
      );
      throw const EmailProvisioningConfigurationException();
    } on Exception catch (error, stackTrace) {
      final scope = _scopeForJid(jid);
      final initializationFailure =
          error is DeltaAllocationException ||
          error is EmailDeltaWorkerRuntimeException;
      if (generation == _credentialSession.generation) {
        if (!hadActiveSession) {
          _unfinishedSetup =
              initializationFailure ||
                  error is EmailProvisioningConfigurationException ||
                  (error is EmailProvisioningException && error.isRecoverable)
              ? request
              : null;
        }
        if (_isProvisioningRuntimeFailure(error)) {
          _recordProvisioningRuntimeFailure(scope);
        }
        _updateSyncState(
          EmailSyncState.error(
            initializationFailure || _isProvisioningRuntimeFailure(error)
                ? _l10n.emailInitializationError
                : _l10n.emailSyncMessageRefreshFailed,
          ),
        );
      }
      _traceEmailOperation(
        'email.ensureProvisioned',
        'error',
        id: traceId,
        fields: <String, Object?>{
          'result': error.runtimeType,
          'elapsedMs': stopwatch.elapsedMilliseconds,
          'runtime': _runtimePhase.name,
        },
      );
      _log.warning('Email provisioning failed.', error, stackTrace);
      if (initializationFailure) {
        throw const EmailProvisioningInitializationException();
      }
      rethrow;
    }
  }

  Future<EmailAccount> _ensureProvisioned({
    required String databasePrefix,
    required String databasePassphrase,
    required String jid,
    String? passwordOverride,
    String? addressOverride,
    bool persistCredentials = true,
    required String traceId,
    required Stopwatch traceStopwatch,
  }) async {
    final generation = _credentialSession.generation;
    final pendingCleanup = _pendingNativeCleanup;
    if (pendingCleanup != null) {
      final cleanupWatch = Stopwatch()..start();
      await pendingCleanup;
      _traceEmailOperation(
        'email.ensureProvisioned.pendingCleanup',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'elapsedMs': cleanupWatch.elapsedMilliseconds,
        },
      );
    }
    final scope = _scopeForJid(jid);
    _provisioningBlockedScope = null;
    final needsInit =
        _databasePrefix != databasePrefix ||
        _databasePassphrase != databasePassphrase;
    _traceEmailOperation(
      'email.ensureProvisioned.init',
      'decision',
      id: traceId,
      fields: <String, Object?>{
        'needsInit': needsInit,
        'scope': scope,
        'activeScope': _activeCredentialScope,
        'runtime': _runtimePhase.name,
      },
    );
    if (needsInit) {
      final initWatch = Stopwatch()..start();
      if (_acceptsRuntimeWork) {
        await _stopRuntime();
      }
      if (generation != _credentialSession.generation) {
        throw const EmailServiceStoppingException();
      }
      _credentialSession.databasePrefix = databasePrefix;
      _credentialSession.databasePassphrase = null;
      await _transport.ensureInitialized(
        databasePrefix: databasePrefix,
        databasePassphrase: databasePassphrase,
      );
      if (generation != _credentialSession.generation) {
        throw const EmailServiceStoppingException();
      }
      _credentialSession.databasePassphrase = databasePassphrase;
      _resetImapCapabilities();
      _attachTransportListener();
      _traceEmailOperation(
        'email.ensureProvisioned.ensureInitialized',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'elapsedMs': initWatch.elapsedMilliseconds,
          'listenerAttached': _listenerAttached,
        },
      );
    }

    if (!_listenerAttached) {
      _attachTransportListener();
    }

    final addressKey = _addressKeyForScope(scope);
    final passwordKey = _passwordKeyForScope(scope);
    final provisionedKey = _provisionedKeyForScope(scope);

    var address = await _credentialStore.read(key: addressKey);
    var password = await _credentialStore.read(key: passwordKey);
    final normalizedOverrideAddress = normalizedAddressValue(addressOverride);
    final selectedAddress = normalizedAddressValue(jid);
    if (selectedAddress == null) {
      throw const EmailProvisioningMissingAddressException();
    }
    if (addressOverride != null &&
        (normalizedOverrideAddress == null ||
            !sameNormalizedAddressValue(
              normalizedOverrideAddress,
              selectedAddress,
            ))) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    final storedAddress = normalizedAddressValue(address);
    if (address != null &&
        (storedAddress == null ||
            !sameNormalizedAddressValue(storedAddress, selectedAddress))) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    var credentialsMutated = false;
    final shouldPersistCredentials = persistCredentials;
    if (address == null || address != selectedAddress) {
      address = selectedAddress;
      credentialsMutated = true;
      if (shouldPersistCredentials) {
        await _credentialStore.write(key: addressKey, value: address);
      }
    }
    final connectionOverrides = _buildConnectionConfig(selectedAddress);

    if (passwordOverride != null &&
        passwordOverride.isNotEmpty &&
        (password == null || password != passwordOverride)) {
      password = passwordOverride;
      credentialsMutated = true;
      if (shouldPersistCredentials) {
        await _storePendingPassword(
          _credentialSession.scopeState(scope),
          password,
        );
      }
    }

    final deltaAccountId =
        !needsInit &&
            _activeCredentialScope == scope &&
            sameNormalizedAddressValue(_activeAccount?.address, selectedAddress)
        ? await _principalDeltaAccountId()
        : await _ensureEmailAccountSession(
            address: selectedAddress,
            createIfMissing: true,
          );
    final storedProvisioned =
        (await _credentialStore.read(key: provisionedKey)) ==
        _credentialTrueValue;
    final ephemerallyProvisioned =
        !shouldPersistCredentials &&
        _credentialSession.isEphemerallyProvisioned(scope);
    var alreadyProvisioned = storedProvisioned;
    if (ephemerallyProvisioned) {
      alreadyProvisioned = true;
    }
    var transportConfigured = false;
    final hasFreshPasswordOverride =
        passwordOverride != null && passwordOverride.isNotEmpty;
    final shouldForceProvisioning =
        credentialsMutated &&
        !ephemerallyProvisioned &&
        (shouldPersistCredentials ||
            hasFreshPasswordOverride ||
            !storedProvisioned);
    if (shouldForceProvisioning) {
      alreadyProvisioned = false;
      _credentialSession.clearEphemeralProvisioning(scope);
      if (shouldPersistCredentials) {
        await _credentialStore.write(
          key: provisionedKey,
          value: _credentialFalseValue,
        );
      }
    }
    if (!shouldForceProvisioning) {
      try {
        transportConfigured = await _transport.isConfigured(
          accountId: deltaAccountId,
        );
      } on DeltaSafeException {
        throw const EmailProvisioningInitializationException();
      }
      alreadyProvisioned = transportConfigured;
    }
    var requiresReconfigure = false;
    if (alreadyProvisioned) {
      requiresReconfigure = await _shouldReconfigureTransport(
        scope: scope,
        deltaAccountId: deltaAccountId,
        connectionOverrides: connectionOverrides,
        persistCredentials: shouldPersistCredentials,
      );
      if (requiresReconfigure) {
        alreadyProvisioned = false;
        _credentialSession.clearEphemeralProvisioning(scope);
        if (shouldPersistCredentials) {
          await _credentialStore.write(
            key: provisionedKey,
            value: _credentialFalseValue,
          );
        }
      }
    }

    final hasPassword = password != null && password.isNotEmpty;
    if (!alreadyProvisioned &&
        !hasPassword &&
        requiresReconfigure &&
        transportConfigured) {
      await _applyConnectionOverridesWithoutPassword(
        deltaAccountId: deltaAccountId,
        connectionOverrides: connectionOverrides,
      );
      await _markConnectionOverridesApplied(
        scope: scope,
        persistCredentials: shouldPersistCredentials,
        connectionOverrides: connectionOverrides,
      );
      if (shouldPersistCredentials) {
        await _credentialStore.write(
          key: provisionedKey,
          value: _credentialTrueValue,
        );
      }
      alreadyProvisioned = true;
      requiresReconfigure = false;
    }

    final needsProvisioning = !alreadyProvisioned;
    String? supportedConfigKeys;
    try {
      supportedConfigKeys = await _transport.getCoreConfig(
        _systemConfigKeysConfigKey,
        accountId: deltaAccountId,
      );
    } on Exception catch (error, stackTrace) {
      _log.fine(
        'Failed to read Delta advertised config keys during provisioning.',
        error,
        stackTrace,
      );
    }
    _log.fine(
      'Email provisioning decision: '
      'accountId=$deltaAccountId '
      'transportConfigured=$transportConfigured '
      'requiresReconfigure=$requiresReconfigure '
      'needsProvisioning=$needsProvisioning '
      'advertisedConfigKeys=${supportedConfigKeys ?? '<unavailable>'}',
    );
    _traceEmailOperation(
      'email.ensureProvisioned',
      'decision',
      id: traceId,
      fields: <String, Object?>{
        'accountId': deltaAccountId,
        'storedProvisioned': storedProvisioned,
        'ephemeralProvisioned': ephemerallyProvisioned,
        'transportConfigured': transportConfigured,
        'credentialsMutated': credentialsMutated,
        'requiresReconfigure': requiresReconfigure,
        'needsProvisioning': needsProvisioning,
        'hasPassword': hasPassword,
        'shouldForceProvisioning': shouldForceProvisioning,
        'elapsedMs': traceStopwatch.elapsedMilliseconds,
      },
    );
    final pausedForProvisioning = needsProvisioning && _acceptsRuntimeWork;
    if (pausedForProvisioning) {
      final stopWatch = Stopwatch()..start();
      await _stopRuntime();
      _traceEmailOperation(
        'email.ensureProvisioned.stopForProvisioning',
        'end',
        id: traceId,
        fields: <String, Object?>{'elapsedMs': stopWatch.elapsedMilliseconds},
      );
    }

    if (needsProvisioning && !hasPassword) {
      throw const EmailProvisioningMissingPasswordException();
    }

    if (needsProvisioning) {
      final provisioningPassword = password!;
      _log.info('Configuring email account credentials');
      try {
        final configureWatch = Stopwatch()..start();
        final configureOverrides = _buildConfigureAccountOverrides(
          address: address,
          password: provisioningPassword,
        );
        await _prepareAccountConfiguration(
          _EmailAccountBinding(
            address: address,
            deltaAccountId: deltaAccountId,
          ),
        );
        await _transport.configureAccount(
          address: address,
          password: provisioningPassword,
          additional: configureOverrides,
          accountId: deltaAccountId,
        );
        if (generation != _credentialSession.generation) {
          throw const EmailServiceStoppingException();
        }
        _traceEmailOperation(
          'email.ensureProvisioned.configureAccount',
          'end',
          id: traceId,
          fields: <String, Object?>{
            'elapsedMs': configureWatch.elapsedMilliseconds,
          },
        );
        _resetImapCapabilities();
        await _markConnectionOverridesApplied(
          scope: scope,
          persistCredentials: shouldPersistCredentials,
          connectionOverrides: connectionOverrides,
        );
        if (shouldPersistCredentials) {
          await _credentialStore.write(
            key: provisionedKey,
            value: _credentialTrueValue,
          );
        } else {
          _credentialSession.markEphemerallyProvisioned(scope);
        }
      } on DeltaSafeException catch (error, stackTrace) {
        if (generation != _credentialSession.generation) {
          throw const EmailServiceStoppingException();
        }
        if (shouldPersistCredentials) {
          await _credentialStore.write(
            key: provisionedKey,
            value: _credentialFalseValue,
          );
        } else {
          _credentialSession.clearEphemeralProvisioning(scope);
        }
        final isTimeout = error.message.toLowerCase().contains('timed out');
        final mapped = DeltaChatExceptionMapper.fromDeltaSafe(
          error,
          operation: 'configure email account',
        );
        final errorType = error.runtimeType;
        _log.warning(
          'Failed to configure email account ($errorType).',
          null,
          stackTrace,
        );
        final shouldClearCredentials =
            credentialsMutated && mapped.code == DeltaChatErrorCode.auth;
        if (shouldClearCredentials) {
          await _clearCredentials(scope);
        }
        if (isTimeout) {
          throw const EmailProvisioningTimeoutException();
        }
        if (mapped.code == DeltaChatErrorCode.network ||
            mapped.code == DeltaChatErrorCode.server) {
          throw const EmailProvisioningNetworkUnavailableException();
        }
        final isAuthFailure = mapped is DeltaAuthException;
        throw isAuthFailure
            ? const EmailProvisioningAuthenticationFailedException()
            : const EmailProvisioningConfigurationException();
      }
    } else {
      _log.fine(
        'Reusing existing email account credentials without reconfiguration.',
      );
    }

    final hydrateWatch = Stopwatch()..start();
    await _hydrateAccountAddress(
      address: address,
      deltaAccountId: deltaAccountId,
    );
    _traceEmailOperation(
      'email.ensureProvisioned.hydrateAccount',
      'end',
      id: traceId,
      fields: <String, Object?>{'elapsedMs': hydrateWatch.elapsedMilliseconds},
    );
    final account = EmailAccount(
      address: address,
      password: password ?? _unknownEmailPassword,
    );
    _activateCredentialAccount(scope: scope, account: account);
    final startWatch = Stopwatch()..start();
    await start();
    _traceEmailOperation(
      'email.ensureProvisioned.startTransport',
      'end',
      id: traceId,
      fields: <String, Object?>{
        'elapsedMs': startWatch.elapsedMilliseconds,
        'runtime': _runtimePhase.name,
        'ioRunning': _transport.isIoRunning,
      },
    );
    final capabilitiesWatch = Stopwatch()..start();
    await _refreshImapCapabilities(force: true);
    _traceEmailOperation(
      'email.ensureProvisioned.refreshImapCapabilities',
      'end',
      id: traceId,
      fields: <String, Object?>{
        'elapsedMs': capabilitiesWatch.elapsedMilliseconds,
      },
    );
    _credentialSession.markEphemerallyProvisioned(scope);
    _clearProvisioningRuntimeFailure(scope);
    final startupSnapshotWatch = Stopwatch()..start();
    await _refreshStartupChatlistSnapshot(accountId: deltaAccountId);
    await _refreshExternalAccountsSnapshot();
    await _refreshEmailHistoryImportPromptStatus();
    _traceEmailOperation(
      'email.ensureProvisioned.startupChatlistSnapshot',
      'end',
      id: traceId,
      fields: <String, Object?>{
        'elapsedMs': startupSnapshotWatch.elapsedMilliseconds,
      },
    );
    return account;
  }

  Future<int> _ensureEmailAccountSession({
    required String address,
    required bool createIfMissing,
  }) async {
    final normalizedAddress = normalizedAddressValue(address);
    if (normalizedAddress == null) {
      throw const EmailProvisioningMissingAddressException();
    }
    final existingAccountIds = _usableDeltaAccountIds(
      await _transport.accountIds(),
    );
    final matchingAccountIds = <int>[];
    var accountIdentityUnavailable = false;
    for (final accountId in existingAccountIds) {
      try {
        await _transport.ensureAccountSession(accountId);
        final accountAddress = await _nativeMailboxAddress(
          accountId,
          requestedAddress: normalizedAddress,
        );
        if (accountAddress == null &&
            sameNormalizedAddressValue(
              _transport.selfJidForAccount(accountId),
              normalizedAddress,
            )) {
          throw const EmailProvisioningAccountUnavailableException();
        }
        if (accountAddress == normalizedAddress) {
          matchingAccountIds.add(accountId);
        }
      } on DeltaSafeException catch (error, stackTrace) {
        accountIdentityUnavailable = true;
        _log.warning(
          'Could not read email account identity for account $accountId.',
          error,
          stackTrace,
        );
      } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
        accountIdentityUnavailable = true;
        _log.warning(
          'Could not read email account identity for account $accountId.',
          error,
          stackTrace,
        );
      }
    }
    if (matchingAccountIds.length > 1) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    if (accountIdentityUnavailable) {
      throw const EmailProvisioningInitializationException();
    }
    if (matchingAccountIds.length == 1) {
      final accountId = matchingAccountIds.single;
      _transport.setPrimaryAccountId(accountId);
      return accountId;
    }

    if (!createIfMissing || !_transport.accountsActive) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    final int deltaAccountId;
    try {
      deltaAccountId = await _transport.createAccount(closed: true);
      if (deltaAccountId == DeltaAccountDefaults.legacyId) {
        throw const EmailProvisioningAccountUnavailableException();
      }
      await _transport.ensureAccountSession(deltaAccountId);
    } on DeltaOperationException {
      throw const EmailProvisioningInitializationException();
    }
    _transport.hydrateAccountAddress(
      address: normalizedAddress,
      accountId: deltaAccountId,
    );
    _transport.setPrimaryAccountId(deltaAccountId);
    return deltaAccountId;
  }

  List<int> _usableDeltaAccountIds(Iterable<int> accountIds) {
    final seen = <int>{};
    final ids = <int>[];
    for (final accountId in accountIds) {
      if (accountId <= DeltaAccountDefaults.legacyId) {
        continue;
      }
      if (seen.add(accountId)) {
        ids.add(accountId);
      }
    }
    if (ids.isEmpty) {
      return const <int>[];
    }
    final primaryAccountId = _transport.primaryAccountId;
    if (primaryAccountId != null && ids.contains(primaryAccountId)) {
      return List<int>.unmodifiable(<int>[
        primaryAccountId,
        ...ids.where((id) => id != primaryAccountId),
      ]);
    }
    return List<int>.unmodifiable(ids);
  }

  bool _isProvisioningRuntimeFailure(Object error) =>
      error is DeltaAllocationException ||
      error is EmailProvisioningAccountUnavailableException;

  void _recordProvisioningRuntimeFailure(String scope) {
    _provisioningBlockedScope = scope;
    if (_activeCredentialScope == scope) {
      _activeAccount = null;
      _activeCredentialScope = null;
    }
    _credentialSession.clearEphemeralProvisioning(scope);
    if (!_blocksRuntimeReentry) {
      _runtimePhase = _EmailRuntimePhase.stopped;
    }
  }

  void _clearProvisioningRuntimeFailure(String scope) {
    if (_provisioningBlockedScope == scope) {
      _provisioningBlockedScope = null;
    }
  }

  Future<bool?> runPasswordChangeWhenReady({
    required String jid,
    required String password,
    required Future<bool?> Function(
      Future<EmailPasswordRefreshResult> Function(bool persistCredentials),
    )
    submit,
  }) async {
    final generation = _credentialSession.generation;
    final epoch = _xmppSessionEpochProvider?.call();
    bool isCurrent() =>
        generation == _credentialSession.generation &&
        epoch == _xmppSessionEpochProvider?.call() &&
        (_xmppSelfJidProvider == null ||
            sameNormalizedAddressValue(_xmppSelfJidProvider.call(), jid)) &&
        _activeCredentialScope == _scopeForJid(jid) &&
        sameNormalizedAddressValue(_activeAccount?.address, jid) &&
        hasActiveSession &&
        !_nativeCleanupPending;
    bool isReady() {
      if (!isCurrent()) return false;
      if (_accountMutationRestore != null) {
        throw const EmailServiceStoppingException();
      }
      return _acceptsRuntimeWork &&
          _transport.isIoRunning &&
          _unfinishedSetup == null;
    }

    if (!isReady() ||
        !_provisioningQueue.isIdle ||
        !_externalAccountQueue.isIdle ||
        !_reconnectRestartQueue.isIdle) {
      return null;
    }

    return _provisioningQueue.run(
      () => _externalAccountQueue.run(
        () => _reconnectRestartQueue.run(() async {
          if (!isReady()) return null;
          final int? connectivity;
          try {
            connectivity = await _readTransportConnectivity(
              source: _EmailSyncSource.unknown,
            );
          } on Exception {
            return null;
          }
          if (connectivity == null ||
              connectivity < _connectivityWorkingMin ||
              !isReady()) {
            return null;
          }
          return submit(
            (persistCredentials) => _updateActivePassword(
              jid: jid,
              password: password,
              persistCredentials: persistCredentials,
              generation: generation,
            ),
          );
        }),
      ),
    );
  }

  Future<EmailPasswordRefreshResult> updatePassword({
    required String jid,
    required String password,
    bool persistCredentials = true,
  }) {
    final generation = _credentialSession.generation;
    return _provisioningQueue.run(() async {
      if (_accountMutationRestore != null || _blocksRuntimeReentry) {
        return EmailPasswordRefreshResult.reconnectPending;
      }
      if (generation != _credentialSession.generation ||
          (_xmppSelfJidProvider != null &&
              !sameNormalizedAddressValue(_xmppSelfJidProvider.call(), jid))) {
        throw const EmailProvisioningAccountUnavailableException();
      }
      final pending = _unfinishedSetup;
      if (!hasActiveSession &&
          pending != null &&
          sameNormalizedAddressValue(pending.jid, jid)) {
        _unfinishedSetup = _EmailSetupRequest(
          jid: jid,
          databasePrefix: pending.databasePrefix,
          databasePassphrase: pending.databasePassphrase,
          passwordOverride: password,
          addressOverride: pending.addressOverride,
          persistCredentials: persistCredentials,
        );
        cacheSessionCredentials(address: jid, password: password);
        return EmailPasswordRefreshResult.reconnectPending;
      }
      return _externalAccountQueue.run(
        () => _updateActivePassword(
          jid: jid,
          password: password,
          persistCredentials: persistCredentials,
          generation: generation,
        ),
      );
    });
  }

  Future<EmailPasswordRefreshResult> _updateActivePassword({
    required String jid,
    required String password,
    required bool persistCredentials,
    required int generation,
  }) async {
    await _ensureReady();
    final scope = _scopeForJid(jid);
    if (scope != _requireActiveScope() ||
        generation != _credentialSession.generation) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    final address = _requiredPrincipalAddress();
    final deltaAccountId = await _principalDeltaAccountId();
    if (persistCredentials) {
      await _storePendingPassword(
        _credentialSession.scopeState(scope),
        password,
      );
    } else {
      _credentialSession.clearScope(
        scope,
        preserveActiveSession: true,
        clearEphemeralState: true,
      );
    }
    final connectionOverrides = _buildConnectionConfig(address);
    final configureOverrides = _buildConfigureAccountOverrides(
      address: address,
      password: password,
    );
    var refreshResult = EmailPasswordRefreshResult.confirmed;
    try {
      await _runAccountMutation(() async {
        _activateCredentialAccount(
          scope: scope,
          account: EmailAccount(address: address, password: password),
        );
        await _prepareAccountConfiguration(
          _EmailAccountBinding(
            address: address,
            deltaAccountId: deltaAccountId,
          ),
        );
        await _transport.configureAccount(
          address: address,
          password: password,
          additional: configureOverrides,
          accountId: deltaAccountId,
        );
      }, generation: generation);
    } on DeltaConfigurationTimeoutException catch (error, stackTrace) {
      refreshResult = EmailPasswordRefreshResult.reconnectPending;
      _updateSyncState(
        EmailSyncState.recovering(_l10n.emailSyncMessageSyncing),
        source: _EmailSyncSource.passwordRefreshPending,
      );
      _log.warning(
        'Timed out refreshing live email credentials after password change; '
        'email reconnect remains pending.',
        error,
        stackTrace,
      );
    }
    if (!_externalAccountSessionIsCurrent(
      scope: scope,
      principalAddress: address,
      generation: generation,
    )) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    if (persistCredentials && refreshResult.isConfirmed) {
      await _credentialStore.write(
        key: _provisionedKeyForScope(scope),
        value: _credentialTrueValue,
      );
    }
    if (refreshResult.isConfirmed) {
      _credentialSession.markEphemerallyProvisioned(scope);
      _resetImapCapabilities();
      await _refreshImapCapabilities(force: true);
      await _hydrateAccountAddress(
        address: address,
        deltaAccountId: deltaAccountId,
      );
      await _markConnectionOverridesApplied(
        scope: scope,
        persistCredentials: persistCredentials,
        connectionOverrides: connectionOverrides,
      );
    }
    return refreshResult;
  }

  Future<void> start() async {
    if (_provisioningBlockedScope != null || !hasActiveSession) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    if (_acceptsRuntimeWork) {
      return;
    }
    if (_blocksRuntimeReentry || _nativeCleanupPending) {
      throw const EmailServiceStoppingException();
    }
    return _startFuture ??= _runStart().whenComplete(() {
      _startFuture = null;
    });
  }

  Future<void> _runStart() async {
    _attachTransportListener();
    final accountIds = await _openRuntimeAccountSessions();
    await _applyNormalExistingHistoryImportPolicy(accountIds: accountIds);
    await _mdnConfigQueue.run(() {
      if (!_canProcessDeltaWork) throw const EmailServiceStoppingException();
      return _applyEmailReadReceiptPreference(accountIds: accountIds);
    });
    if (!_canProcessDeltaWork) throw const EmailServiceStoppingException();
    await _transport.start();
    if (!_canProcessDeltaWork) throw const EmailServiceStoppingException();
    _runtimePhase = _EmailRuntimePhase.running;
    _mailboxAccountsSubscription ??= externalAccountsStream.listen((_) {
      _startImapSyncLoop();
      if (!_mailAppVisible && !_hasLinkedMailboxes) {
        _cancelSentPoll();
      } else if (_sentPollTimer == null) {
        _scheduleSentPoll(_imapSentPollIntervalSingleConnection);
      }
    });
    _scheduleSentPoll(Duration.zero);
    _startImapSyncLoop();
  }

  Future<List<int>> _openRuntimeAccountSessions() async {
    final generation = _credentialSession.generation;
    final epoch = _deltaOperationQueueEpoch;
    final principalAccountId = principalDeltaAccountId;
    void requireCurrent() {
      if (epoch != _deltaOperationQueueEpoch ||
          generation != _credentialSession.generation ||
          principalAccountId != principalDeltaAccountId ||
          _blocksRuntimeReentry) {
        throw const EmailServiceStoppingException();
      }
    }

    final accountIds = _usableDeltaAccountIds(await _transport.accountIds());
    requireCurrent();
    if (principalAccountId == null ||
        !accountIds.contains(principalAccountId)) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    final openedAccountIds = <int>[];
    for (final accountId in accountIds) {
      requireCurrent();
      await _runLinkedAccountFailureIsolated(
        accountId: accountId,
        operation: 'open email account for runtime',
        body: () async {
          await _transport.ensureAccountSession(accountId);
          requireCurrent();
          if (accountId != principalAccountId &&
              await _transport.getCoreConfig(
                    ExternalEmailProvider.pendingLinkConfigKey,
                    accountId: accountId,
                  ) ==
                  '1') {
            requireCurrent();
            await _rollbackExternalDeltaAccount(_transport, accountId);
            return;
          }
          if (accountId != principalAccountId &&
              !await _transport.isConfigured(accountId: accountId)) {
            return;
          }
          requireCurrent();
          final address = await _readOpenAccountAddress(accountId);
          requireCurrent();
          final bccSelf = EmailDeltaRuntime.bccSelfValue(
            address,
            isPrincipal:
                accountId == principalAccountId &&
                sameNormalizedAddressValue(activeAccount?.address, address),
          );
          final savedBccSelf = await _transport.getCoreConfig(
            EmailDeltaRuntime.bccSelfConfigKey,
            accountId: accountId,
          );
          if (savedBccSelf != bccSelf) {
            requireCurrent();
            await _transport.setCoreConfig(
              key: EmailDeltaRuntime.bccSelfConfigKey,
              value: bccSelf,
              accountId: accountId,
            );
          }
          openedAccountIds.add(accountId);
        },
      );
    }
    requireCurrent();
    return List<int>.unmodifiable(openedAccountIds);
  }

  Future<bool> _runLinkedAccountFailureIsolated({
    required int accountId,
    required String operation,
    required Future<void> Function() body,
  }) async {
    try {
      await body();
      return true;
    } on ExternalEmailAccountFailure catch (error, stackTrace) {
      if (!_canIsolateLinkedAccountFailure(accountId)) rethrow;
      _logLinkedAccountFailure(operation, accountId, error, stackTrace);
      return false;
    } on DeltaSafeException catch (error, stackTrace) {
      if (!_canIsolateLinkedAccountFailure(accountId)) rethrow;
      _logLinkedAccountFailure(operation, accountId, error, stackTrace);
      return false;
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      if (!_canIsolateLinkedAccountFailure(accountId)) rethrow;
      _logLinkedAccountFailure(operation, accountId, error, stackTrace);
      return false;
    } on DeltaChatException catch (error, stackTrace) {
      if (!_canIsolateLinkedAccountFailure(accountId)) rethrow;
      _logLinkedAccountFailure(operation, accountId, error, stackTrace);
      return false;
    } on EmailProvisioningException catch (error, stackTrace) {
      if (!_canIsolateLinkedAccountFailure(accountId)) rethrow;
      _logLinkedAccountFailure(operation, accountId, error, stackTrace);
      return false;
    }
  }

  bool _canIsolateLinkedAccountFailure(int accountId) {
    final principalAccountId = principalDeltaAccountId;
    return principalAccountId != null && accountId != principalAccountId;
  }

  void _logLinkedAccountFailure(
    String operation,
    int accountId,
    Object error,
    StackTrace stackTrace,
  ) {
    _log.warning(
      'Could not $operation for linked account $accountId.',
      error,
      stackTrace,
    );
  }

  Future<void> stop() => _stopRuntime(releaseForegroundLease: true);

  Future<void> _stopRuntime({bool releaseForegroundLease = false}) async {
    _cancelExistingHistoryImports();
    final pendingCleanup = _pendingNativeCleanup;
    if (pendingCleanup != null) {
      await pendingCleanup;
    }
    final transport = _transport;
    final existing = _stopFuture;
    if (existing != null && identical(_stopFutureTransport, transport)) {
      if (releaseForegroundLease) await _stopForegroundKeepalive();
      await existing;
      return;
    }
    if (!_acceptsRuntimeWork &&
        !_listenerAttached &&
        _runtimePhase != _EmailRuntimePhase.stopFailed) {
      if (releaseForegroundLease) await _stopForegroundKeepalive();
      return;
    }
    final future = _runStop(
      transport,
      releaseForegroundLease: releaseForegroundLease,
    );
    _stopFuture = future;
    _stopFutureTransport = transport;
    try {
      await future;
    } on Exception {
      if (_runtimePhase == _EmailRuntimePhase.stopping) {
        _runtimePhase = _EmailRuntimePhase.stopFailed;
      }
      rethrow;
    } finally {
      if (identical(_stopFuture, future)) {
        _stopFuture = null;
        _stopFutureTransport = null;
      }
    }
  }

  Future<void> _runStop(
    EmailDeltaRuntime transport, {
    required bool releaseForegroundLease,
  }) async {
    if (_runtimePhase != _EmailRuntimePhase.disposing) {
      _runtimePhase = _EmailRuntimePhase.stopping;
    }
    _lastConnectivityValue = null;
    _lastHealthyConnectivityReadAt = null;
    _updateSyncState(const EmailSyncState.uninitialized());
    _detachTransportListener(transport: transport);
    if (releaseForegroundLease) await _stopForegroundKeepalive();
    _stopImapSyncLoop();
    _cancelContactsSyncTimer();
    _cancelConnectivityDowngrade();
    _suppressedConnectivityChangedEvents = 0;
    _clearNotificationQueue();
    _resetEmailContentPreparation();
    _resetEmailOriginalContent();
    _contactsSyncQueue.reset();
    _chatlistSyncQueue.reset();
    _emailBlocklistCoreStateQueue.reset();
    _chatlistRefreshTasks.clear();
    _lastChatlistRefreshCompletedAt = null;
    _lastChatlistRefreshCompletedAccountId = null;
    _readStateQueue.reset();
    _imapSyncQueue.reset();
    _networkSignalQueue.reset();
    _networkTransitionQueue.reset();
    _pendingNetworkTransition = null;
    _activeNetworkTransition = null;
    _reconnectCatchUpQueue.reset();
    _channelOverflowRecoveryQueue.reset();
    _credentialSession.invalidateBootstrapOperations();
    await _drainDeltaOperationQueueForShutdown();
    await _resetDeltaOperationQueue();
    final starting = _startFuture;
    if (starting != null) await _awaitRuntimeWorkForStop(starting);
    final stopTransport = _transport;
    if (!identical(stopTransport, transport)) {
      _detachTransportListener(transport: stopTransport);
    }
    try {
      await stopTransport.stop();
    } finally {
      if (_runtimePhase == _EmailRuntimePhase.disposing) {
        await _releaseForegroundKeepaliveResources();
      }
    }
    if (_runtimePhase == _EmailRuntimePhase.stopping) {
      _runtimePhase = _EmailRuntimePhase.stopped;
    }
  }

  Future<void> _drainDeltaOperationQueueForShutdown() async {
    await _deltaOperationQueue;
  }

  Future<void> ensureEventChannelActive() async {
    if (_blocksRuntimeReentry) {
      return;
    }
    if (_provisioningBlockedScope != null || !hasActiveSession) {
      return;
    }
    if (!_listenerAttached) {
      _attachTransportListener();
    }
    final isInitialized =
        _databasePrefix != null && _databasePassphrase != null;
    if (!isInitialized) {
      _log.fine('Email transport start skipped; not provisioned.');
      return;
    }
    if (!_acceptsRuntimeWork) {
      await start();
    }
  }

  Future<void> shutdown({
    String? jid,
    bool clearCredentials = false,
    EmailShutdownMode mode = EmailShutdownMode.graceful,
  }) async {
    if (mode == EmailShutdownMode.logout) {
      await shutdownForLogout(jid: jid, clearCredentials: clearCredentials);
      return;
    }
    _clearExternalAccountSessionState();
    final String? credentialScope;
    if (clearCredentials) {
      final providedJid = jid;
      if (providedJid == null) {
        throw const EmailProvisioningMissingAddressException();
      }
      final scope = _scopeForJid(providedJid);
      if (scope.isEmpty) {
        throw const EmailProvisioningMissingAddressException();
      }
      credentialScope = scope;
    } else {
      credentialScope = null;
    }
    final pendingCleanup = _pendingNativeCleanup;
    if (pendingCleanup != null) {
      await pendingCleanup;
    }
    _runtimePhase = _EmailRuntimePhase.disposing;
    _updateSyncState(const EmailSyncState.uninitialized());
    try {
      await stop();
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Email transport stop failed during shutdown',
        error,
        stackTrace,
      );
    }
    _resetImapCapabilities();
    if (clearCredentials) {
      await _clearCredentials(credentialScope!);
    }
    try {
      await _disposeTransportForCleanup(_transport, failOnError: true);
    } finally {
      _credentialSession.clearRuntime();
      _runtimePhase = _EmailRuntimePhase.stopped;
      _setEmailHistoryImportPromptStatus(
        EmailHistoryImportPromptStatus.hidden,
        source: _EmailSyncSource.unknown,
      );
    }
  }

  Future<bool> shutdownForLogout({
    required String? jid,
    required bool clearCredentials,
  }) => _shutdownForLogout(jid: jid, clearCredentials: clearCredentials);

  Future<void> cleanupUnregisterLocalData({
    required String databasePrefix,
    String? databasePassphrase,
  }) async {
    final normalizedPrefix = tryNormalizeAppOwnedPathSegment(databasePrefix);
    if (normalizedPrefix == null) {
      _log.warning(
        'Skipping email storage cleanup for invalid database prefix.',
      );
      return;
    }
    final pendingCleanup = _pendingNativeCleanup;
    if (pendingCleanup != null) {
      await pendingCleanup;
    }
    await _drainDeltaOperationQueueForShutdown();
    if (await _deleteStorageArtifactsWithTransport(
      _transport,
      databasePrefix: normalizedPrefix,
    )) {
      return;
    }
    final cleanupTransport = _transportFactory();
    try {
      await cleanupTransport.deleteStorageArtifacts(
        databasePrefix: normalizedPrefix,
      );
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      final passphrase = databasePassphrase;
      if (passphrase == null || passphrase.isEmpty) {
        _log.warning(
          'Failed to delete email storage without an initialized Delta worker.',
          error,
          stackTrace,
        );
        return;
      }
      await cleanupTransport.ensureInitialized(
        databasePrefix: normalizedPrefix,
        databasePassphrase: passphrase,
      );
      await cleanupTransport.deleteStorageArtifacts(
        databasePrefix: normalizedPrefix,
      );
    } finally {
      await _disposeTransportForCleanup(cleanupTransport);
    }
  }

  Future<bool> _deleteStorageArtifactsWithTransport(
    EmailDeltaRuntime transport, {
    required String databasePrefix,
  }) async {
    try {
      await transport.deleteStorageArtifacts(databasePrefix: databasePrefix);
      return true;
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      _log.fine(
        'Active email transport could not delete storage artifacts.',
        error,
        stackTrace,
      );
      return false;
    }
  }

  Future<void> close() async {
    await _hostedAccountSubscription?.cancel();
    _hostedAccountSubscription = null;
    await _mailPushHintSubscription?.cancel();
    _mailPushHintSubscription = null;
    await shutdown();
    await _providerSpamMoveReadySubscription.cancel();
    await _emailBlocklistCoreReadySubscription.cancel();
    _foregroundBridge?.unregisterListener(foregroundClientEmailDelta);
  }

  Future<bool> _shutdownForLogout({
    required String? jid,
    required bool clearCredentials,
  }) async {
    _runtimePhase = _EmailRuntimePhase.disposing;
    _updateSyncState(const EmailSyncState.uninitialized());
    _clearExternalAccountSessionState();
    _cancelExistingHistoryImports();
    final transport = _transport;
    final matchingStopFuture = identical(_stopFutureTransport, transport)
        ? _stopFuture
        : null;
    final pendingRuntimeWork = _awaitRuntimeWorkForStop(
      _pendingRuntimeWorkForNativeCleanup(),
    );
    final pendingDatabaseRuntimeWork = _pendingDatabaseRuntimeWorkForLogout();

    _detachTransportListener(transport: transport);
    final activeOperationBarrier = _stopTransportEventDeliveryForLogout(
      transport,
    );
    await _runLogoutStep(
      'foreground keepalive release',
      _stopForegroundKeepalive,
    );
    _stopImapSyncLoop();
    _cancelContactsSyncTimer();
    _cancelConnectivityDowngrade();
    _suppressedConnectivityChangedEvents = 0;
    _clearNotificationQueue();
    _resetRuntimeQueues();
    _credentialSession.invalidateBootstrapOperations();
    await _resetDeltaOperationQueue();
    _resetImapCapabilities();

    await _runLogoutStep(
      'app database drain',
      () => _awaitRuntimeWorkForStop(pendingDatabaseRuntimeWork),
    );

    var durableCleanupSucceeded = true;
    if (clearCredentials) {
      final scope = jid == null ? null : _scopeForJid(jid);
      if (scope == null || scope.isEmpty) {
        durableCleanupSucceeded = false;
      } else {
        try {
          if (!await _runLogoutStep(
            'credential cleanup',
            () => _clearCredentials(scope),
          )) {
            durableCleanupSucceeded = false;
          }
        } on Exception catch (error, stackTrace) {
          durableCleanupSucceeded = false;
          _log.warning(
            'Failed to clear stored email credentials during logout',
            error,
            stackTrace,
          );
        }
      }
    }
    _credentialSession.clearRuntime(clearEphemeralState: true);
    _setEmailHistoryImportPromptStatus(
      EmailHistoryImportPromptStatus.hidden,
      source: _EmailSyncSource.unknown,
    );
    final nativeDurableCleanupSucceeded = await _startNativeLogoutCleanup(
      transport: transport,
      pendingRuntimeWork: pendingRuntimeWork,
      activeStop: activeOperationBarrier,
      matchingStopFuture: matchingStopFuture,
    );
    return durableCleanupSucceeded && nativeDurableCleanupSucceeded;
  }

  void _clearExternalAccountSessionState() {
    _credentialSession.generation += 1;
    _unfinishedSetup = null;
    _deferredSetup = null;
    _pendingSubmissionRecords.clear();
    _authenticatedNativeSessions.clear();
    _authenticationAttempts.clear();
    _externalAccounts = ExternalEmailAccountsSnapshot.empty;
    _externalAuthenticationFailures.clear();
    _externalAccountFailures.clear();
    _publishExternalAccounts();
  }

  Future<void> _stopTransportEventDeliveryForLogout(
    EmailDeltaRuntime transport,
  ) async {
    try {
      await transport.stopEventDeliveryForLogout();
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Email transport event delivery stop failed during logout cleanup',
        error,
        stackTrace,
      );
    }
  }

  Future<void> _pendingRuntimeWorkForNativeCleanup() async {
    await Future.wait<void>([
      ?_startFuture,
      _deltaOperationQueue,
      _channelOverflowRecoveryQueue.pending,
      _imapSyncQueue.pending,
      _backgroundFetchQueue.pending,
      _networkSignalQueue.pending,
      _networkTransitionQueue.pending,
      _reconnectCatchUpQueue.pending,
      _reconnectRestartQueue.pending,
      _contactsSyncQueue.pending,
      _chatlistSyncQueue.pending,
      _readStateQueue.pending,
      _mdnConfigQueue.pending,
      _externalAccountQueue.pending,
    ]);
  }

  Future<void> _pendingDatabaseRuntimeWorkForLogout() async {
    await _pendingAppDatabaseOperations();
  }

  Future<T> _trackAppDatabaseOperation<T>(Future<T> Function() operation) {
    final future = Future<T>.sync(operation);
    late final Future<void> tracked;
    tracked = future.then<void>((_) {}, onError: (_, _) {});
    _activeAppDatabaseOperations.add(tracked);
    tracked.whenComplete(() {
      _activeAppDatabaseOperations.remove(tracked);
    });
    return future;
  }

  Future<void> _pendingAppDatabaseOperations() async {
    while (_activeAppDatabaseOperations.isNotEmpty) {
      await Future.wait(_activeAppDatabaseOperations.toList(growable: false));
    }
  }

  void _resetRuntimeQueues() {
    _resetEmailContentPreparation();
    _resetEmailOriginalContent();
    _channelOverflowRecoveryQueue.reset();
    _imapSyncQueue.reset();
    _networkSignalQueue.reset();
    _networkTransitionQueue.reset();
    _pendingNetworkTransition = null;
    _activeNetworkTransition = null;
    _reconnectCatchUpQueue.reset();
    _reconnectRestartQueue.reset();
    _contactsSyncQueue.reset();
    _chatlistSyncQueue.reset();
    _emailBlocklistCoreStateQueue.reset();
    _chatlistRefreshTasks.clear();
    _lastChatlistRefreshCompletedAt = null;
    _lastChatlistRefreshCompletedAccountId = null;
    _readStateQueue.reset();
    _mdnConfigQueue.reset();
  }

  Future<bool> _startNativeLogoutCleanup({
    required EmailDeltaRuntime transport,
    required Future<void> pendingRuntimeWork,
    required Future<void>? activeStop,
    required Future<void>? matchingStopFuture,
  }) async {
    final pendingCleanup = _pendingNativeCleanup;
    if (pendingCleanup != null) {
      return pendingCleanup;
    }
    final cleanup = _runNativeLogoutCleanup(
      transport: transport,
      pendingRuntimeWork: pendingRuntimeWork,
      activeStop: activeStop,
      matchingStopFuture: matchingStopFuture,
    );
    _pendingNativeCleanup = cleanup;
    try {
      final durableCleanupSucceeded = await cleanup;
      if (identical(_transport, transport)) {
        _replaceTransportAfterNativeCleanup(transport);
      }
      if (_runtimePhase == _EmailRuntimePhase.disposing) {
        _runtimePhase = _EmailRuntimePhase.stopped;
      }
      return durableCleanupSucceeded;
    } finally {
      if (identical(_pendingNativeCleanup, cleanup)) {
        _pendingNativeCleanup = null;
      }
    }
  }

  Future<void> _awaitRuntimeWorkForStop(Future<void> pendingRuntimeWork) async {
    try {
      await pendingRuntimeWork;
    } on EmailServiceStoppingException {
      return;
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Pending email runtime work failed during shutdown',
        error,
        stackTrace,
      );
    }
  }

  Future<T> _runLogoutStep<T>(
    String phase,
    Future<T> Function() operation,
  ) async {
    final elapsed = Stopwatch()..start();
    Logger(
      SafeLogging.profileTraceLoggerName,
    ).info('Email logout: $phase started');
    try {
      return await operation();
    } finally {
      Logger(SafeLogging.profileTraceLoggerName).info(
        'Email logout: $phase finished elapsedMs=${elapsed.elapsedMilliseconds}',
      );
    }
  }

  Future<bool> _runNativeLogoutCleanup({
    required EmailDeltaRuntime transport,
    required Future<void> pendingRuntimeWork,
    required Future<void>? activeStop,
    required Future<void>? matchingStopFuture,
  }) async {
    await _runLogoutStep(
      'transport stop',
      () => _stopTransportForNativeLogoutCleanup(
        transport: transport,
        activeStop: activeStop,
        matchingStopFuture: matchingStopFuture,
      ),
    );
    await _runLogoutStep('service request drain', () => pendingRuntimeWork);

    Object? runtimeCleanupError;
    StackTrace? runtimeCleanupStackTrace;

    Future<void> attemptRuntimeCleanup(
      String step,
      Future<void> Function() operation,
    ) async {
      try {
        await _runLogoutStep(step, operation);
      } on Exception catch (error, stackTrace) {
        runtimeCleanupError ??= error;
        runtimeCleanupStackTrace ??= stackTrace;
        _log.warning(
          'Email native logout cleanup failed: $step',
          error,
          stackTrace,
        );
      }
    }

    await attemptRuntimeCleanup(
      'transport dispose',
      () => _disposeTransportForCleanup(transport, failOnError: true),
    );
    await attemptRuntimeCleanup(
      'foreground lease release',
      _releaseForegroundKeepaliveResources,
    );

    if (runtimeCleanupError != null) {
      Error.throwWithStackTrace(
        const EmailServiceStoppingException(),
        runtimeCleanupStackTrace!,
      );
    }
    return true;
  }

  Future<void> _disposeTransportForCleanup(
    EmailDeltaRuntime transport, {
    bool failOnError = false,
  }) async {
    try {
      await transport.dispose();
    } on Exception catch (error, stackTrace) {
      _log.warning('Failed to dispose email transport', error, stackTrace);
      if (failOnError) {
        rethrow;
      }
    }
  }

  Future<void> _stopTransportForNativeLogoutCleanup({
    required EmailDeltaRuntime transport,
    required Future<void>? activeStop,
    required Future<void>? matchingStopFuture,
  }) async {
    var stopped = false;
    try {
      await activeStop;
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Email transport event stop failed before native logout cleanup',
        error,
        stackTrace,
      );
    }
    if (matchingStopFuture != null) {
      try {
        await matchingStopFuture;
        stopped = true;
      } on Exception catch (error, stackTrace) {
        _log.warning(
          'In-flight email transport stop failed during logout cleanup',
          error,
          stackTrace,
        );
      }
    }
    if (stopped) {
      return;
    }
    try {
      await transport.stop();
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Email transport native stop failed during logout cleanup',
        error,
        stackTrace,
      );
    }
  }

  void _replaceTransportAfterNativeCleanup(EmailDeltaRuntime oldTransport) {
    if (!identical(_transport, oldTransport)) {
      return;
    }
    final nextTransport = _transportFactory();
    _configureTransport(nextTransport);
    _transport = nextTransport;
  }

  Future<Chat> ensureChatForAddress({
    required String address,
    String? displayName,
  }) async {
    await _ensureReady();
    final String scope = _requireActiveScope();
    final _EmailAccountBinding account = await _accountBindingForScope(
      scope: scope,
    );
    return _ensureChatForAccount(
      scope: scope,
      account: account,
      address: address,
      displayName: displayName,
    );
  }

  Future<List<String>> availableEmailConversationAccounts() async {
    return List<String>.unmodifiable([
      for (final account in await emailConversationAccountChoices())
        if (switch (account.unavailableReason) {
          null ||
          ConversationAccountUnavailableReason.subscriptionRequired ||
          ConversationAccountUnavailableReason.sendingAccessUnknown => true,
          _ => false,
        })
          account.address,
    ]);
  }

  Future<List<ConversationAccountChoice>>
  emailConversationAccountChoices() async {
    final addresses = <String>{};
    final principalAddress = normalizedAddressValue(activeAccount?.address);
    if (principalAddress != null) addresses.add(principalAddress);
    for (final account in externalAccounts.accounts) {
      final address = normalizedAddressValue(account.address);
      if (address != null) addresses.add(address);
    }
    return List<ConversationAccountChoice>.unmodifiable([
      for (final address in addresses)
        ConversationAccountChoice(
          address: address,
          unavailableReason:
              !hasActiveSession || !_acceptsRuntimeWork || _nativeCleanupPending
              ? ConversationAccountUnavailableReason.unavailable
              : switch (sendingAvailabilityForAddress(address)) {
                  EmailSendingAvailability.available => null,
                  EmailSendingAvailability.eligibilityUnknown =>
                    ConversationAccountUnavailableReason.sendingAccessUnknown,
                  EmailSendingAvailability.subscriptionRequired =>
                    ConversationAccountUnavailableReason.subscriptionRequired,
                  EmailSendingAvailability.authenticationRequired =>
                    ConversationAccountUnavailableReason.authenticationRequired,
                  EmailSendingAvailability.unavailable =>
                    ConversationAccountUnavailableReason.unavailable,
                },
        ),
    ]);
  }

  Future<Chat> ensureChatForAccountAddress({
    required String accountAddress,
    required String address,
    String? displayName,
    bool provisional = false,
  }) async {
    final generation = _credentialSession.generation;
    await _ensureReady();
    final scope = _requireActiveScope();
    if (provisional
        ? !sendingAvailabilityForAddress(
            accountAddress,
          ).permitsConversationOpening
        : !canSendFromAddress(accountAddress)) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    final account = await _accountBindingForAddress(accountAddress);
    if (provisional) {
      final accountJid = validatedEmailAddress(accountAddress);
      final peerJid = validatedEmailAddress(address);
      if (accountJid == null || peerJid == null) {
        throw const EmailProvisioningAccountUnavailableException();
      }
      final name = displayName?.trim();
      final chat = await _trackAppDatabaseOperation(() async {
        final db = await _databaseBuilder();
        if (scope != _requireActiveScope() ||
            generation != _credentialSession.generation ||
            !sendingAvailabilityForAddress(
              accountAddress,
            ).permitsConversationOpening) {
          throw const EmailProvisioningAccountUnavailableException();
        }
        return db.transaction(() async {
          final existing = await db.getDirectChat(
            accountJid: accountJid,
            peerJid: peerJid,
          );
          final chat = await db.ensureDirectChat(
            accountJid: accountJid,
            peerJid: peerJid,
            transport: MessageTransport.email,
            provisional: true,
          );
          if (existing != null ||
              chat.isSelfChat ||
              name == null ||
              name.isEmpty) {
            return chat;
          }
          await db.updateChat(
            chatId: chat.chatId,
            changes: ChatsCompanion(title: Value(name)),
          );
          return chat.copyWith(title: name);
        });
      });
      if (scope != _requireActiveScope() ||
          generation != _credentialSession.generation) {
        throw const EmailProvisioningAccountUnavailableException();
      }
      return chat;
    }
    return _ensureChatForAccount(
      scope: scope,
      account: account,
      address: address,
      displayName: displayName,
    );
  }

  Future<Chat> _ensureChatForAccount({
    required String scope,
    required _EmailAccountBinding account,
    required String address,
    required String? displayName,
  }) async {
    await _ensureAccountConfigured(scope: scope, account: account);
    final chatId = await _guardDeltaOperation(
      operation: 'ensure email chat',
      body: () => _transport.ensureChatForAddress(
        address: address,
        displayName: displayName,
        accountId: account.deltaAccountId,
      ),
    );
    return _waitForChat(chatId, accountId: account.deltaAccountId);
  }

  Future<void> createContactAddress({
    required String address,
    String? displayName,
  }) async {
    final operationEpoch = _xmppSessionEpochProvider?.call();
    await _ensureReady();
    final String scope = _requireActiveScope();
    final _EmailAccountBinding account = await _accountBindingForScope(
      scope: scope,
    );
    await _ensureAccountConfigured(scope: scope, account: account);
    final saveManualContact = _saveManualContact;
    if (saveManualContact != null) {
      if (operationEpoch == null ||
          operationEpoch != _xmppSessionEpochProvider?.call() ||
          !_canProcessDeltaWork) {
        throw const EmailServiceStoppingException();
      }
      await _trackAppDatabaseOperation(
        () => saveManualContact(address: address, displayName: displayName),
      );
    }
    await _guardDeltaOperation(
      operation: 'add email contact',
      body: () => _transport.createContact(
        address: address,
        displayName: displayName,
        accountId: account.deltaAccountId,
      ),
    );
  }

  Future<void> addContactAddress({
    required String address,
    String? displayName,
  }) async {
    await createContactAddress(address: address, displayName: displayName);
    await syncContactsFromCore();
  }

  Future<Chat> ensureChatForEmailChat(String chatId) async {
    final binding = await _bindEmailChat(chatId);
    final db = await _databaseBuilder();
    final stored = await db.getChat(binding.chat.chatId);
    if (stored == null) {
      throw StateError('Bound email chat disappeared.');
    }
    return stored;
  }

  Future<Chat?> resolveForwardTarget(Contact target) async {
    final targetChat = target.chat;
    if (targetChat != null) {
      return ensureChatForEmailChat(targetChat.chatId);
    }
    final address = target.address?.trim();
    if (address == null || address.isEmpty) {
      return null;
    }
    return ensureChatForAddress(
      address: address,
      displayName: target.providedDisplayName,
    );
  }

  String _requiredOutgoingSenderJid({
    required Chat chat,
    required int accountId,
  }) {
    final accountJid = normalizedAddressValue(chat.accountJid);
    final accountSender = normalizedAddressValue(
      _transport.selfJidForAccount(accountId),
    );
    if (accountJid == null ||
        accountSender == null ||
        accountSender.isDeltaPlaceholderJid ||
        !sameNormalizedAddressValue(accountJid, accountSender)) {
      throw StateError('Email sender identity is unavailable.');
    }
    return accountJid;
  }

  String? get _submissionPrincipal =>
      HostedAccountService.normalizedAccountJid(_xmppSelfJidProvider?.call());

  EmailSubmissionSession _captureSubmissionSession() =>
      EmailSubmissionSession._(
        principal: _submissionPrincipal,
        generation: _credentialSession.generation,
        epoch: _xmppSessionEpochProvider?.call(),
        transport: _transport,
      );

  bool _isCurrentSubmissionSession(EmailSubmissionSession session) =>
      !_nativeCleanupPending &&
      !_blocksRuntimeReentry &&
      session.principal == _submissionPrincipal &&
      session.generation == _credentialSession.generation &&
      session.epoch == _xmppSessionEpochProvider?.call() &&
      identical(session.transport, _transport);

  void _requireCurrentSubmissionSession(EmailSubmissionSession session) {
    if (!_isCurrentSubmissionSession(session)) {
      throw const EmailServiceStoppingException();
    }
  }

  Future<EmailSubmissionSession> beginComposerSend(
    ComposerSendSource source,
  ) async {
    final session = _captureSubmissionSession();
    if (kEnableDemoChats) return session;
    final accountAddress = await _senderForSource(source);
    return _approveSubmission(session, accountAddress);
  }

  Future<String> _senderForSource(ComposerSendSource source) async {
    final String? address;
    switch (source) {
      case ChosenSendAccount(:final accountJid):
        address = normalizedAddressValue(accountJid);
      case ExistingSendConversation(:final chatId):
        final db = await _databaseBuilder();
        final chat = await db.getChat(chatId);
        address = chat == null || chat.isDetachedArchive
            ? null
            : normalizedAddressValue(chat.accountJid);
    }
    if (address == null) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    return address;
  }

  Future<EmailSubmissionSession> _approveSubmission(
    EmailSubmissionSession session,
    String? senderAddress,
  ) async {
    _requireCurrentSubmissionSession(session);
    if (senderAddress == null ||
        _sendingAvailabilityForAddress(
              senderAddress,
              checkEntitlement: false,
            ) !=
            EmailSendingAvailability.available) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    if (session._senderAddress != null &&
        !sameNormalizedAddressValue(session._senderAddress, senderAddress)) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    final principal = _requiredPrincipalAddress();
    HostedSendingGrant? grant;
    if (session._senderAddress == null &&
        HostedAccountService.isHostedAccount(principal) &&
        !sameNormalizedAddressValue(principal, senderAddress)) {
      grant = await _hostedAccountService?.externalSendingGrantFor(principal);
      _requireCurrentSubmissionSession(session);
      if (grant == null) {
        throw const EmailServiceExternalSendingUnavailableException();
      }
    }
    final binding = await _accountBindingForAddress(senderAddress);
    if (binding.deltaAccountId != principalDeltaAccountId &&
        await session.transport.getCoreConfig(
              ExternalEmailProvider.pendingLinkConfigKey,
              accountId: binding.deltaAccountId,
            ) ==
            '1') {
      throw const EmailProvisioningAccountUnavailableException();
    }
    _requireCurrentSubmissionSession(session);
    if (session._senderAddress != null) {
      if (binding.deltaAccountId != session._senderAccountId) {
        throw const EmailProvisioningAccountUnavailableException();
      }
      return session;
    }
    return EmailSubmissionSession._(
      principal: session.principal,
      generation: session.generation,
      epoch: session.epoch,
      transport: session.transport,
      senderAddress: binding.address,
      senderAccountId: binding.deltaAccountId,
      grant: grant,
    );
  }

  Future<HostedSendingGrant?> Function(int) _submissionAuthorizer({
    required EmailSubmissionSession session,
    required String principalAddress,
    required String senderAddress,
    required int accountId,
  }) {
    final external = !sameNormalizedAddressValue(
      principalAddress,
      senderAddress,
    );
    return (nativeAccountId) async {
      final principal = session.principal;
      if ((external &&
              !sameNormalizedAddressValue(principal, principalAddress)) ||
          session._senderAccountId != accountId ||
          !sameNormalizedAddressValue(session._senderAddress, senderAddress) ||
          principalDeltaAccountId == null ||
          (external
              ? principalDeltaAccountId == accountId
              : principalDeltaAccountId != accountId) ||
          !_isCurrentSubmissionSession(session) ||
          !hasActiveSession ||
          !_acceptsRuntimeWork ||
          nativeAccountId != accountId ||
          !sameNormalizedAddressValue(
            _activeAccount?.address,
            principalAddress,
          ) ||
          !sameNormalizedAddressValue(
            session.transport.selfJidForAccount(accountId),
            senderAddress,
          ) ||
          _sendingAvailabilityForAddress(
                senderAddress,
                checkEntitlement: false,
              ) !=
              EmailSendingAvailability.available) {
        return null;
      }
      if (external && HostedAccountService.isHostedAccount(principalAddress)) {
        return session._grant;
      }
      return const HostedSendingGrant.untilDenied();
    };
  }

  Future<EmailSubmissionResult> _sendAndRecordEmail({
    required EmailSubmissionSession session,
    required int chatId,
    required Chat chat,
    required int accountId,
    required Future<EmailSubmissionResult> Function(
      Future<HostedSendingGrant?> Function(int)? authorizeSubmission,
    )
    send,
    String? quotingStanzaId,
    String? shareId,
    bool assignOriginator = false,
    bool forwarded = false,
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
  }) async {
    if (!_isCurrentSubmissionSession(session)) {
      return const EmailSubmissionNotSubmitted(EmailServiceStoppingException());
    }
    final generation = session.generation;
    final operationEpoch = session.epoch;
    final transport = session.transport;
    final principalAddress = _requiredPrincipalAddress();
    final senderAccountJid = normalizedAddressValue(chat.accountJid);
    if (senderAccountJid == null ||
        session._senderAccountId != accountId ||
        !sameNormalizedAddressValue(session._senderAddress, senderAccountJid)) {
      return const EmailSubmissionNotSubmitted(
        EmailServiceExternalSendingUnavailableException(),
      );
    }
    final result = await send(
      _submissionAuthorizer(
        session: session,
        principalAddress: principalAddress,
        senderAddress: senderAccountJid,
        accountId: accountId,
      ),
    );
    if (result is! EmailSubmissionAccepted) return result;
    final record = _EmailSubmissionRecord(
      generation: generation,
      accountId: accountId,
      messageId: result.messageId,
      chatId: chatId,
      localChatId: chat.chatId,
      shareId: shareId,
      quotingStanzaId: quotingStanzaId,
      assignOriginator: assignOriginator,
      forwarded: forwarded,
      forwardedFromJid: forwardedFromJid,
      forwardedOriginalSenderLabel: forwardedOriginalSenderLabel,
    );
    final EmailSubmissionAccepted recorded;
    if (result.localPersistenceFailed) {
      recorded = result;
    } else {
      recorded = await _recordAcceptedSubmission(
        result,
        () => _writeSubmissionRecord(
          record,
          hydrate: !transport.persistsAppStateInternally,
        ),
      );
    }
    if (generation == _credentialSession.generation) {
      if (recorded.localPersistenceFailed) {
        _pendingSubmissionRecords[record.key] = record;
      }
      if (operationEpoch != null) {
        await _acceptMessageRequestAfterSend?.call(chat.chatId, operationEpoch);
      }
      if (generation != _credentialSession.generation) return recorded;
      _reportSuccessfulEmailSend(
        chat: chat,
        accountId: accountId,
        principalAddress: principalAddress,
      );
    }
    return recorded;
  }

  void _checkSubmissionRecordSession(_EmailSubmissionRecord record) {
    if (record.generation != _credentialSession.generation ||
        _nativeCleanupPending) {
      throw const EmailServiceStoppingException();
    }
  }

  Future<void> _writeSubmissionRecord(
    _EmailSubmissionRecord record, {
    required bool hydrate,
  }) async {
    _checkSubmissionRecordSession(record);
    final db = await _databaseBuilder();
    _checkSubmissionRecordSession(record);
    final chat = await db.getChatByDeltaChatId(
      record.chatId,
      accountId: record.accountId,
    );
    _checkSubmissionRecordSession(record);
    if (chat == null || chat.chatId != record.localChatId) {
      throw const EmailServiceMissingRecipientMetadataException();
    }
    if (hydrate) {
      final stored = await db.getMessageByDeltaId(
        record.messageId,
        deltaAccountId: record.accountId,
      );
      _checkSubmissionRecordSession(record);
      if (stored == null) {
        await _deltaConsumerForAccount(
          record.accountId,
        ).hydrateSubmittedMessage(
          messageId: record.messageId,
          nativeChatId: record.chatId,
          localChatId: record.localChatId,
        );
        _checkSubmissionRecordSession(record);
      }
    }
    final shareId = record.shareId;
    if (shareId != null) {
      await db.insertMessageCopy(
        shareId: shareId,
        dcMsgId: record.messageId,
        dcChatId: record.chatId,
        dcAccountId: record.accountId,
      );
      _checkSubmissionRecordSession(record);
    }
    final quote = record.quotingStanzaId;
    if (quote != null) {
      await _patchOutgoingEmailQuote(
        db: db,
        msgId: record.messageId,
        accountId: record.accountId,
        chatId: record.chatId,
        quotingStanzaId: quote,
      );
      _checkSubmissionRecordSession(record);
    }
    if (record.assignOriginator && shareId != null) {
      await db.assignShareOriginator(
        shareId: shareId,
        originatorDcAccountId: record.accountId,
        originatorDcMsgId: record.messageId,
      );
      _checkSubmissionRecordSession(record);
    }
    if (record.forwarded) {
      final message = await db.getMessageByDeltaId(
        record.messageId,
        deltaAccountId: record.accountId,
      );
      _checkSubmissionRecordSession(record);
      if (message == null) {
        throw const DeltaOperationException('Accepted email is not projected.');
      }
      if (!message.isForwarded) {
        await db.updateMessage(
          message.copyWith(
            pseudoMessageData: message.pseudoMessageDataWithForwarded(
              forwardedFromJid: record.forwardedFromJid,
              forwardedOriginalSenderLabel: record.forwardedOriginalSenderLabel,
            ),
          ),
        );
        _checkSubmissionRecordSession(record);
      }
    }
  }

  Future<void> _retrySubmissionRecords({int? accountId}) async {
    final records = _pendingSubmissionRecords.values.toList(growable: false);
    for (final record in records) {
      if (accountId != null && record.accountId != accountId) continue;
      if (!identical(_pendingSubmissionRecords[record.key], record)) continue;
      final result = await _recordAcceptedSubmission(
        EmailSubmissionAccepted(messageId: record.messageId),
        () => _writeSubmissionRecord(record, hydrate: true),
      );
      if (!result.localPersistenceFailed &&
          identical(_pendingSubmissionRecords[record.key], record)) {
        _pendingSubmissionRecords.remove(record.key);
      }
    }
  }

  Future<EmailSubmissionResult> _prepareSubmission(
    Future<EmailSubmissionResult> Function() prepare,
  ) async {
    try {
      return await prepare();
    } on FanOutValidationException catch (error) {
      return EmailSubmissionNotSubmitted(error);
    } on EmailServiceException catch (error) {
      return EmailSubmissionNotSubmitted(error);
    } on EmailProvisioningException catch (error) {
      return EmailSubmissionNotSubmitted(error);
    } on DeltaChatException catch (error) {
      return EmailSubmissionNotSubmitted(error);
    } on DeltaSafeException catch (error) {
      return EmailSubmissionNotSubmitted(error);
    } on FileSystemException catch (error) {
      return EmailSubmissionNotSubmitted(error);
    } on SqliteException catch (error) {
      return EmailSubmissionNotSubmitted(error);
    } on DriftRemoteException catch (error) {
      final cause = error.remoteCause;
      if (cause is! SqliteException) rethrow;
      return EmailSubmissionNotSubmitted(cause);
    } on FormatException catch (error) {
      return EmailSubmissionNotSubmitted(error);
    } on TimeoutException catch (error) {
      return EmailSubmissionNotSubmitted(error);
    } on EmailDeltaWorkerRuntimeException catch (error) {
      return EmailSubmissionNotSubmitted(error);
    }
  }

  Future<EmailSubmissionAccepted> _recordAcceptedSubmission(
    EmailSubmissionAccepted result,
    Future<void> Function() record,
  ) async {
    try {
      await record();
      return result;
    } on EmailServiceException catch (error, stackTrace) {
      _log.warning('Failed to record accepted email.', error, stackTrace);
    } on EmailProvisioningException catch (error, stackTrace) {
      _log.warning('Failed to record accepted email.', error, stackTrace);
    } on DeltaChatException catch (error, stackTrace) {
      _log.warning('Failed to record accepted email.', error, stackTrace);
    } on DeltaSafeException catch (error, stackTrace) {
      _log.warning('Failed to record accepted email.', error, stackTrace);
    } on FileSystemException catch (error, stackTrace) {
      _log.warning('Failed to record accepted email.', error, stackTrace);
    } on SqliteException catch (error, stackTrace) {
      _log.warning('Failed to record accepted email.', error, stackTrace);
    } on DriftRemoteException catch (error, stackTrace) {
      if (error.remoteCause is! SqliteException) rethrow;
      _log.warning('Failed to record accepted email.', error, stackTrace);
    } on FormatException catch (error, stackTrace) {
      _log.warning('Failed to record accepted email.', error, stackTrace);
    } on TimeoutException catch (error, stackTrace) {
      _log.warning('Failed to record accepted email.', error, stackTrace);
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      _log.warning('Failed to record accepted email.', error, stackTrace);
    }
    return result.withLocalPersistenceFailure();
  }

  void _reportSuccessfulEmailSend({
    required Chat chat,
    required int accountId,
    required String principalAddress,
  }) {
    final recipientAddress = _recipientAddressForChat(chat);
    final senderAddress = _requiredOutgoingSenderJid(
      chat: chat,
      accountId: accountId,
    );
    _reportSuccessfulEmailAddresses(
      recipientAddress: recipientAddress,
      senderAddress: senderAddress,
      principalAddress: principalAddress,
    );
  }

  void _reportSuccessfulEmailAddresses({
    required String recipientAddress,
    required String? senderAddress,
    required String principalAddress,
  }) {
    final recipient = recipientAddress.trim();
    if (recipient.isEmpty) {
      return;
    }
    final sender = senderAddress?.trim();
    _successfulEmailSendController.add(
      EmailSendSuccess(
        recipientAddress: recipient,
        senderAddress: sender == null || sender.isEmpty ? null : sender,
        principalAddress: principalAddress,
      ),
    );
  }

  Future<void> _patchOutgoingEmailQuote({
    required XmppDatabase db,
    required int msgId,
    required int accountId,
    required int chatId,
    required String quotingStanzaId,
  }) async {
    final row = await db.getMessageByDeltaId(msgId, deltaAccountId: accountId);
    if (row == null || row.replyStanzaId != null) {
      return;
    }
    await db.updateMessage(row.copyWith(replyStanzaId: quotingStanzaId));
  }

  Future<EmailSubmissionResult> sendMessage({
    required String chatId,
    required String body,
    String? subject,
    String? htmlBody,
    bool forwarded = false,
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
    String? quotedStanzaId,
    Message? quotedMessage,
    EmailSubmissionSession? sendSession,
  }) => _prepareSubmission(() async {
    final submissionSession = sendSession ?? _captureSubmissionSession();
    _validateOutgoingSubject(subject);
    if (quotedStanzaId != null && quotedMessage != null) {
      throw ArgumentError('An email send cannot carry two quote identities.');
    }
    String? localQuoteReference;
    if (quotedMessage != null) {
      localQuoteReference = quotedMessage.stanzaID;
    } else {
      localQuoteReference = quotedStanzaId;
    }
    if (kEnableDemoChats) {
      final chat = await _storedEmailChat(chatId: chatId);
      return EmailSubmissionAccepted(
        messageId: await _sendDemoEmailMessage(
          chat: chat,
          body: body,
          subject: subject,
          htmlBody: htmlBody,
          forwarded: forwarded,
          forwardedFromJid: forwardedFromJid,
          forwardedOriginalSenderLabel: forwardedOriginalSenderLabel,
          quotedStanzaId: localQuoteReference,
        ),
      );
    }
    final targetChat = await _storedEmailOutboundChat(chatId: chatId);
    final ({Chat chat, Message message})? source;
    if (quotedMessage != null) {
      source = await _storedReplySource(quotedMessage);
    } else if (quotedStanzaId != null) {
      source = await _storedReplySourceById(
        quotedStanzaId,
        chatId: targetChat.chatId,
      );
    } else {
      source = null;
    }
    final String? replyToRfc724Mid;
    if (source != null) {
      await _validateStoredReplyTarget(targetChat, source);
      localQuoteReference = source.message.stanzaID;
      replyToRfc724Mid = source.message.isEmailBacked
          ? _requiredEmailReplyWireId(source.message)
          : null;
    } else {
      replyToRfc724Mid = null;
    }
    return _sendEmailText(
      submissionSession: await _approveSubmission(
        submissionSession,
        targetChat.accountJid,
      ),
      targetChat: targetChat,
      body: body,
      subject: subject,
      htmlBody: htmlBody,
      localQuoteReference: localQuoteReference,
      replyToRfc724Mid: replyToRfc724Mid,
      forwarded: forwarded,
      forwardedFromJid: forwardedFromJid,
      forwardedOriginalSenderLabel: forwardedOriginalSenderLabel,
    );
  });

  Future<EmailSubmissionResult> _sendEmailText({
    required EmailSubmissionSession submissionSession,
    required Chat targetChat,
    required String body,
    String? subject,
    String? htmlBody,
    String? localQuoteReference,
    String? replyToRfc724Mid,
    bool forwarded = false,
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
  }) async {
    _validateOutgoingSubject(subject);
    _requireCurrentSubmissionSession(submissionSession);
    final binding = await _bindEmailChat(targetChat.chatId);
    final deltaChatId = binding.deltaChatId;
    final mode = _outgoingEncryptionModeForAccount(binding.account);
    await _ensureReady();
    final normalizedSubject = _normalizeSubject(subject);
    final payload = _outgoingTextPayload(body: body, htmlBody: htmlBody);
    String? shareId;
    if (normalizedSubject != null) {
      shareId = const Uuid().v4();
      final db = await _databaseBuilder();
      final participants = _shareParticipants(
        shareId: shareId,
        chats: [binding.chat],
      );
      final shareRecord = MessageShareData(
        shareId: shareId,
        originatorDcMsgId: null,
        subjectToken: null,
        subject: normalizedSubject,
        createdAt: DateTime.timestamp(),
        participantCount: participants.length,
      );
      await db.createMessageShare(
        share: shareRecord,
        participants: participants,
      );
    }
    final result = await _sendAndRecordEmail(
      session: submissionSession,
      chatId: deltaChatId,
      chat: binding.chat,
      accountId: binding.deltaAccountId,
      send: (authorize) => _transport.sendText(
        chatId: deltaChatId,
        body: payload.text,
        subject: normalizedSubject,
        shareId: shareId,
        localBodyOverride: payload.text,
        htmlBody: payload.htmlBody,
        quotingStanzaId: localQuoteReference,
        replyToRfc724Mid: replyToRfc724Mid,
        accountId: binding.deltaAccountId,
        authorizeSubmission: authorize,
        forcePlaintext: mode.forcePlaintext,
        skipAutocrypt: mode.skipAutocrypt,
      ),
      quotingStanzaId: localQuoteReference,
      shareId: shareId,
      assignOriginator: true,
      forwarded: forwarded,
      forwardedFromJid: forwardedFromJid,
      forwardedOriginalSenderLabel: forwardedOriginalSenderLabel,
    );
    return result;
  }

  Future<EmailSubmissionResult> sendAttachment({
    required String chatId,
    required EmailAttachment attachment,
    String? subject,
    String? htmlCaption,
    Message? quotedDraft,
    bool forwarded = false,
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
    String? quotedStanzaId,
    EmailSubmissionSession? sendSession,
  }) => _prepareSubmission(() async {
    final submissionSession = sendSession ?? _captureSubmissionSession();
    if (quotedDraft != null && quotedStanzaId != null) {
      throw ArgumentError(
        'An email attachment cannot carry two quote identities.',
      );
    }
    final syntheticReply = syntheticEmailReplyEnvelope(
      body: attachment.caption?.trim() ?? '',
      subject: subject,
      quotedDraft: quotedDraft,
      htmlBody: htmlCaption,
    );
    final effectiveSubject = syntheticReply?.subject ?? subject;
    _validateOutgoingSubject(effectiveSubject);
    final effectiveHtmlCaption = syntheticReply?.htmlBody ?? htmlCaption;
    final effectiveAttachment = syntheticReply == null
        ? attachment
        : attachment.copyWith(
            caption: syntheticReply.body.isEmpty ? null : syntheticReply.body,
          );
    final draftQuotedStanzaId = syntheticReply == null
        ? quotedStanzaId
        : syntheticReply.quotedStanzaId;
    if (kEnableDemoChats) {
      final chat = await _storedEmailChat(chatId: chatId);
      return EmailSubmissionAccepted(
        messageId: await _sendDemoEmailAttachment(
          chat: chat,
          attachment: effectiveAttachment,
          subject: effectiveSubject,
          htmlCaption: effectiveHtmlCaption,
          forwarded: forwarded,
          forwardedFromJid: forwardedFromJid,
          forwardedOriginalSenderLabel: forwardedOriginalSenderLabel,
          quotedStanzaId: draftQuotedStanzaId,
        ),
      );
    }
    final ({Chat chat, Message message})? source;
    if (quotedDraft != null) {
      source = await _storedReplySource(quotedDraft);
    } else if (quotedStanzaId != null) {
      source = await _storedReplySourceById(quotedStanzaId, chatId: chatId);
    } else {
      source = null;
    }
    var storedQuotedStanzaId = draftQuotedStanzaId;
    if (source != null) {
      storedQuotedStanzaId = source.message.stanzaID;
    }
    final targetChat = await _storedEmailOutboundChat(chatId: chatId);
    if (source != null) {
      await _validateStoredReplyTarget(targetChat, source);
    }
    final String? replyToRfc724Mid;
    if (source != null) {
      replyToRfc724Mid = source.message.isEmailBacked
          ? _requiredEmailReplyWireId(source.message)
          : null;
    } else {
      replyToRfc724Mid = null;
    }
    return _sendEmailAttachment(
      submissionSession: await _approveSubmission(
        submissionSession,
        targetChat.accountJid,
      ),
      targetChat: targetChat,
      effectiveAttachment: effectiveAttachment,
      effectiveSubject: effectiveSubject,
      effectiveHtmlCaption: effectiveHtmlCaption,
      storedQuotedStanzaId: storedQuotedStanzaId,
      replyToRfc724Mid: replyToRfc724Mid,
      forwarded: forwarded,
      forwardedFromJid: forwardedFromJid,
      forwardedOriginalSenderLabel: forwardedOriginalSenderLabel,
    );
  });

  Future<EmailSubmissionResult> _sendEmailAttachment({
    required EmailSubmissionSession submissionSession,
    required Chat targetChat,
    required EmailAttachment effectiveAttachment,
    String? effectiveSubject,
    String? effectiveHtmlCaption,
    String? storedQuotedStanzaId,
    String? replyToRfc724Mid,
    CalendarMethod? calendarMethod,
    bool forwarded = false,
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
  }) async {
    _validateOutgoingSubject(effectiveSubject);
    _requireCurrentSubmissionSession(submissionSession);
    final binding = await _bindEmailChat(targetChat.chatId);
    final deltaChatId = binding.deltaChatId;
    final mode = _outgoingEncryptionModeForAccount(binding.account);
    await _ensureReady();
    final normalizedSubject = _normalizeSubject(effectiveSubject);
    final payload = _outgoingTextPayload(
      body: effectiveAttachment.caption,
      htmlBody: effectiveHtmlCaption,
    );
    String? shareId;
    if (normalizedSubject != null) {
      shareId = const Uuid().v4();
      final db = await _databaseBuilder();
      final participants = _shareParticipants(
        shareId: shareId,
        chats: [binding.chat],
      );
      final shareRecord = MessageShareData(
        shareId: shareId,
        originatorDcMsgId: null,
        subjectToken: null,
        subject: normalizedSubject,
        createdAt: DateTime.timestamp(),
        participantCount: participants.length,
      );
      await db.createMessageShare(
        share: shareRecord,
        participants: participants,
      );
    }
    final pendingAttachment = effectiveAttachment.copyWith(
      caption: payload.text,
    );
    final result = await _sendAndRecordEmail(
      session: submissionSession,
      chatId: deltaChatId,
      chat: binding.chat,
      accountId: binding.deltaAccountId,
      send: (authorize) => calendarMethod == null
          ? _transport.sendAttachment(
              chatId: deltaChatId,
              attachment: pendingAttachment,
              subject: normalizedSubject,
              shareId: shareId,
              captionOverride: payload.text,
              htmlCaption: payload.htmlBody,
              quotingStanzaId: storedQuotedStanzaId,
              replyToRfc724Mid: replyToRfc724Mid,
              accountId: binding.deltaAccountId,
              authorizeSubmission: authorize,
              forcePlaintext: mode.forcePlaintext,
              skipAutocrypt: mode.skipAutocrypt,
            )
          : _transport.sendCalendarAttachment(
              chatId: deltaChatId,
              method: calendarMethod,
              attachment: pendingAttachment,
              subject: normalizedSubject,
              shareId: shareId,
              captionOverride: payload.text,
              htmlCaption: payload.htmlBody,
              quotingStanzaId: storedQuotedStanzaId,
              replyToRfc724Mid: replyToRfc724Mid,
              accountId: binding.deltaAccountId,
              authorizeSubmission: authorize,
              forcePlaintext: mode.forcePlaintext,
              skipAutocrypt: mode.skipAutocrypt,
            ),
      quotingStanzaId: storedQuotedStanzaId,
      shareId: shareId,
      assignOriginator: true,
      forwarded: forwarded,
      forwardedFromJid: forwardedFromJid,
      forwardedOriginalSenderLabel: forwardedOriginalSenderLabel,
    );
    return result;
  }

  Future<FanOutSendReport> fanOutSend({
    required ComposerSendSource source,
    required List<EmailRecipientIntent> targets,
    String? body,
    String? htmlBody,
    EmailAttachment? attachment,
    String? htmlCaption,
    String? shareId,
    String? subject,
    bool allowAutomaticThreading = true,
    DraftQuoteTarget? savedEmailReply,
    String? quotedStanzaId,
    Message? quotedMessage,
    CalendarMethod? calendarMethod,
    int? quotedDeltaMsgId,
    EmailSubmissionSession? sendSession,
  }) async {
    final session = sendSession ?? _captureSubmissionSession();
    _validateOutgoingSubject(subject);
    if ([quotedStanzaId, quotedMessage, savedEmailReply].nonNulls.length > 1) {
      throw ArgumentError('A fan-out send cannot carry two quote identities.');
    }
    String? localQuoteReference;
    if (quotedMessage != null) {
      localQuoteReference = quotedMessage.stanzaID;
    } else {
      localQuoteReference = quotedStanzaId;
    }
    if (kEnableDemoChats) {
      return _fanOutSendDemo(
        targets: targets,
        body: body,
        htmlBody: htmlBody,
        attachment: attachment,
        htmlCaption: htmlCaption,
        shareId: shareId,
        subject: subject,
        quotedStanzaId: localQuoteReference,
      );
    }
    if (targets.isEmpty) {
      throw const FanOutNoRecipientsException();
    }
    if (targets.length > composeRecipientLimit) {
      throw const FanOutTooManyRecipientsException(composeRecipientLimit);
    }
    if (calendarMethod != null) {
      if (!calendarMethod.isRequest &&
          !calendarMethod.isReply &&
          !calendarMethod.isCancel) {
        throw ArgumentError.value(
          calendarMethod,
          'calendarMethod',
          'Unsupported iTIP method',
        );
      }
      if (attachment == null) {
        throw ArgumentError.notNull('attachment');
      }
    }
    final normalizedSubject = _normalizeSubject(subject);
    final hasSubject = normalizedSubject != null;
    final hasAttachment = attachment != null;
    final bodyPayload = _outgoingTextPayload(body: body, htmlBody: htmlBody);
    final hasBody = bodyPayload.text.isNotEmpty;
    if (!hasBody && !hasAttachment && !hasSubject) {
      throw const FanOutEmptyMessageException();
    }
    await _ensureReady();
    _requireCurrentSubmissionSession(session);
    final sendingAccountAddress = await _senderForSource(source);
    final submissionSession = await _approveSubmission(
      session,
      sendingAccountAddress,
    );
    final db = await _databaseBuilder();
    final Chat? quotedChat;
    final String? replyToRfc724Mid;
    if (quotedMessage == null) {
      quotedChat = null;
      replyToRfc724Mid =
          savedEmailReply != null &&
              savedEmailReply.emailAccountJid == sendingAccountAddress
          ? savedEmailReply.emailMessageId
          : null;
    } else {
      final source = await _storedReplySource(quotedMessage);
      quotedChat = source.chat;
      localQuoteReference = source.message.stanzaID;
      replyToRfc724Mid = source.message.isEmailBacked
          ? _requiredEmailReplyWireId(source.message)
          : null;
    }
    final String effectiveShareId;
    final MessageShareData? existingShare;
    if (shareId == null) {
      effectiveShareId = const Uuid().v4();
      existingShare = null;
    } else {
      effectiveShareId = shareId;
      existingShare = await db.getMessageShareById(shareId);
    }
    final String? effectiveSubject;
    if (normalizedSubject == null) {
      _validateOutgoingSubject(existingShare?.subject);
      effectiveSubject = _normalizeSubject(existingShare?.subject);
    } else {
      effectiveSubject = normalizedSubject;
    }
    final submissionGeneration = _credentialSession.generation;
    final resolution = await _resolveFanOutTargets(
      targets,
      accountAddress: sendingAccountAddress,
    );
    final targetChatsByJid = resolution.chatByJid;
    if (targetChatsByJid.isEmpty) {
      return FanOutSendReport(
        shareId: effectiveShareId,
        subject: normalizedSubject,
        statuses: [
          for (final resolved in resolution.unresolved)
            FanOutRecipientStatus(
              recipientKey: resolved.intent.recipientKey,
              requestedTarget: resolved.requestedTarget,
              state: FanOutRecipientState.notSubmitted,
              error: const FanOutResolveFailedException(),
            ),
        ],
      );
    }
    final existingParticipants = <MessageParticipantData>[];
    final existingCopies = <MessageCopyData>[];
    if (shareId != null) {
      existingParticipants.addAll(await db.getParticipantsForShare(shareId));
      existingCopies.addAll(await db.getMessageCopiesForShare(shareId));
    }
    final captionPayload = _outgoingTextPayload(
      body: calendarMethod == null ? attachment?.caption : bodyPayload.text,
      htmlBody: calendarMethod == null ? htmlCaption : bodyPayload.htmlBody,
    );
    final participants = _shareParticipants(
      shareId: effectiveShareId,
      chats: targetChatsByJid.values,
      existingParticipants: existingParticipants,
    );
    final shareRecord = MessageShareData(
      shareId: effectiveShareId,
      originatorDcAccountId: existingShare?.originatorDcAccountId,
      originatorDcMsgId: existingShare?.originatorDcMsgId,
      subjectToken: existingShare?.subjectToken,
      subject: effectiveSubject,
      createdAt: existingShare?.createdAt ?? DateTime.timestamp(),
      participantCount: participants.length,
    );
    await db.createMessageShare(share: shareRecord, participants: participants);

    final statuses = <FanOutRecipientStatus>[
      for (final resolved in resolution.unresolved)
        FanOutRecipientStatus(
          recipientKey: resolved.intent.recipientKey,
          requestedTarget: resolved.requestedTarget,
          state: FanOutRecipientState.notSubmitted,
          error: const FanOutResolveFailedException(),
        ),
    ];
    final bool originatorAlreadyCaptured =
        existingShare?.originatorDcAccountId != null &&
        existingShare?.originatorDcMsgId != null;
    _EmailSubmissionRecord? originatorRecord;

    Future<
      ({
        String chatId,
        Chat chat,
        int? accountId,
        int? nativeChatId,
        EmailSubmissionResult submission,
      })
    >
    sendTo(Chat entry) async {
      _EmailChatBinding? binding;
      final EmailAttachment? outgoingAttachment = attachment?.copyWith(
        caption: captionPayload.text,
      );
      final submission = await _prepareSubmission(() async {
        if (quotedChat != null) {
          _validateEmailFanOutQuoteTarget(
            targetChat: entry,
            sourceChat: quotedChat,
          );
        }
        final resolvedBinding = await _bindEmailChat(entry.chatId);
        if (sendSession == null && !canSendFromAddress(sendingAccountAddress)) {
          throw const EmailServiceExternalSendingUnavailableException();
        }
        if (!sameNormalizedAddressValue(
              resolvedBinding.account.address,
              sendingAccountAddress,
            ) ||
            !sameNormalizedAddressValue(
              resolvedBinding.chat.peerJid,
              entry.peerJid,
            ) ||
            submissionGeneration != _credentialSession.generation ||
            !_isCurrentSubmissionSession(submissionSession)) {
          throw const EmailProvisioningAccountUnavailableException();
        }
        binding = resolvedBinding;
        final chatId = resolvedBinding.deltaChatId;
        for (final MessageCopyData copy in existingCopies) {
          if (copy.dcChatId == chatId &&
              copy.dcAccountId == resolvedBinding.deltaAccountId) {
            return EmailSubmissionAccepted(messageId: copy.dcMsgId);
          }
        }
        final mode = _outgoingEncryptionModeForAccount(resolvedBinding.account);
        final EmailSubmissionResult result;
        if (outgoingAttachment != null) {
          result = await _sendAndRecordEmail(
            session: submissionSession,
            chatId: chatId,
            chat: resolvedBinding.chat,
            accountId: resolvedBinding.deltaAccountId,
            shareId: effectiveShareId,
            quotingStanzaId: localQuoteReference,
            send: (authorize) => calendarMethod == null
                ? _transport.sendAttachment(
                    chatId: chatId,
                    attachment: outgoingAttachment,
                    subject: effectiveSubject,
                    shareId: effectiveShareId,
                    captionOverride: captionPayload.text,
                    htmlCaption: captionPayload.htmlBody,
                    quotingStanzaId: localQuoteReference,
                    replyToRfc724Mid: replyToRfc724Mid,
                    allowAutomaticThreading: allowAutomaticThreading,
                    accountId: resolvedBinding.deltaAccountId,
                    authorizeSubmission: authorize,
                    forcePlaintext: mode.forcePlaintext,
                    skipAutocrypt: mode.skipAutocrypt,
                  )
                : _transport.sendCalendarAttachment(
                    chatId: chatId,
                    attachment: outgoingAttachment,
                    method: calendarMethod,
                    subject: effectiveSubject,
                    shareId: effectiveShareId,
                    captionOverride: captionPayload.text,
                    htmlCaption: captionPayload.htmlBody,
                    quotingStanzaId: localQuoteReference,
                    quotedMessageId: quotedDeltaMsgId,
                    replyToRfc724Mid: replyToRfc724Mid,
                    allowAutomaticThreading: allowAutomaticThreading,
                    accountId: resolvedBinding.deltaAccountId,
                    authorizeSubmission: authorize,
                    forcePlaintext: mode.forcePlaintext,
                    skipAutocrypt: mode.skipAutocrypt,
                  ),
          );
        } else {
          result = await _sendAndRecordEmail(
            session: submissionSession,
            chatId: chatId,
            chat: resolvedBinding.chat,
            accountId: resolvedBinding.deltaAccountId,
            shareId: effectiveShareId,
            quotingStanzaId: localQuoteReference,
            send: (authorize) => _transport.sendText(
              chatId: chatId,
              body: bodyPayload.text,
              subject: effectiveSubject,
              shareId: effectiveShareId,
              localBodyOverride: bodyPayload.text,
              htmlBody: bodyPayload.htmlBody,
              quotingStanzaId: localQuoteReference,
              replyToRfc724Mid: replyToRfc724Mid,
              allowAutomaticThreading: allowAutomaticThreading,
              accountId: resolvedBinding.deltaAccountId,
              authorizeSubmission: authorize,
              forcePlaintext: mode.forcePlaintext,
              skipAutocrypt: mode.skipAutocrypt,
            ),
          );
        }
        return result;
      });
      return (
        chatId: entry.chatId,
        chat: binding == null ? entry : binding!.chat,
        accountId: binding?.deltaAccountId,
        nativeChatId: binding?.deltaChatId,
        submission: submission,
      );
    }

    final results =
        <
          ({
            String chatId,
            Chat chat,
            int? accountId,
            int? nativeChatId,
            EmailSubmissionResult submission,
          })
        >[];
    final targetsToSend = targetChatsByJid.values.toList(growable: false);
    for (
      var index = 0;
      index < targetsToSend.length;
      index += _fanOutConcurrentOps
    ) {
      final chunk = targetsToSend
          .skip(index)
          .take(_fanOutConcurrentOps)
          .toList();
      results.addAll(await Future.wait(chunk.map(sendTo)));
    }

    for (final result in results) {
      final resolvedTargets = resolution.targetsByChatJid[result.chatId];
      if (resolvedTargets == null) {
        throw StateError('Submitted email has no requested recipients.');
      }
      for (final resolved in resolvedTargets) {
        statuses.add(
          FanOutRecipientStatus.fromSubmission(
            recipientKey: resolved.intent.recipientKey,
            requestedTarget: resolved.requestedTarget,
            resolvedChat: result.chat,
            submission: result.submission,
          ),
        );
      }
      if (!originatorAlreadyCaptured && originatorRecord == null) {
        if (result.submission case EmailSubmissionAccepted(:final messageId)) {
          final accountId = result.accountId;
          if (accountId == null) {
            throw StateError('Accepted email has no originating account.');
          }
          final nativeChatId = result.nativeChatId;
          if (nativeChatId == null) {
            throw StateError('Accepted email has no native conversation.');
          }
          originatorRecord = _EmailSubmissionRecord(
            generation: submissionGeneration,
            accountId: accountId,
            messageId: messageId,
            chatId: nativeChatId,
            localChatId: result.chat.chatId,
            shareId: effectiveShareId,
            quotingStanzaId: localQuoteReference,
            assignOriginator: true,
          );
        }
      }
    }

    final resolvedOriginatorRecord = originatorRecord;
    if (!originatorAlreadyCaptured && resolvedOriginatorRecord != null) {
      final originatorResult = await _recordAcceptedSubmission(
        EmailSubmissionAccepted(messageId: resolvedOriginatorRecord.messageId),
        () async {
          _checkSubmissionRecordSession(resolvedOriginatorRecord);
          await db.assignShareOriginator(
            shareId: effectiveShareId,
            originatorDcAccountId: resolvedOriginatorRecord.accountId,
            originatorDcMsgId: resolvedOriginatorRecord.messageId,
          );
          _checkSubmissionRecordSession(resolvedOriginatorRecord);
        },
      );
      if (originatorResult.localPersistenceFailed) {
        if (submissionGeneration == _credentialSession.generation) {
          _pendingSubmissionRecords[resolvedOriginatorRecord.key] =
              resolvedOriginatorRecord;
        }
        for (var index = 0; index < statuses.length; index++) {
          statuses[index] = statuses[index].withLocalPersistenceFailure();
        }
      }
    }

    final attachmentWarning =
        hasAttachment &&
        targetChatsByJid.length > 1 &&
        attachment.sizeBytes > _attachmentFanOutWarningBytes;

    return FanOutSendReport(
      shareId: effectiveShareId,
      subject: effectiveSubject,
      statuses: statuses,
      attachmentWarning: attachmentWarning,
    );
  }

  Future<FanOutSendReport> sendCalendarSchedulingMessage({
    required String accountAddress,
    required List<EmailRecipientIntent> targets,
    required EmailAttachment attachment,
    required CalendarMethod method,
    required String subject,
    required String body,
    String? htmlBody,
    String? quotedStanzaId,
    int? quotedDeltaMsgId,
  }) => fanOutSend(
    source: ChosenSendAccount(accountAddress),
    targets: targets,
    attachment: attachment,
    htmlCaption: htmlBody,
    subject: subject,
    body: body,
    quotedStanzaId: quotedStanzaId,
    calendarMethod: method,
    quotedDeltaMsgId: quotedDeltaMsgId,
  );

  Future<FanOutSendReport> _fanOutSendDemo({
    required List<EmailRecipientIntent> targets,
    String? body,
    String? htmlBody,
    EmailAttachment? attachment,
    String? htmlCaption,
    String? shareId,
    String? subject,
    String? quotedStanzaId,
  }) async {
    if (targets.isEmpty) {
      throw const FanOutNoRecipientsException();
    }
    if (targets.length > composeRecipientLimit) {
      throw const FanOutTooManyRecipientsException(composeRecipientLimit);
    }
    final normalizedSubject = _normalizeSubject(subject);
    final bodyPayload = _outgoingTextPayload(body: body, htmlBody: htmlBody);
    if (bodyPayload.text.isEmpty &&
        attachment == null &&
        normalizedSubject == null) {
      throw const FanOutEmptyMessageException();
    }
    final effectiveShareId = shareId ?? const Uuid().v4();
    final chatsByJid = <String, Chat>{};
    final targetsByChatJid = <String, List<EmailRecipientIntent>>{};
    for (final target in targets) {
      final chat = _demoChatForTarget(target);
      chatsByJid.putIfAbsent(chat.chatId, () => chat);
      targetsByChatJid.putIfAbsent(chat.chatId, () => []).add(target);
    }
    final statuses = <FanOutRecipientStatus>[];
    for (final entry in chatsByJid.entries) {
      final chat = entry.value;
      final resolvedTargets = targetsByChatJid[entry.key]!;
      try {
        if (attachment != null) {
          final captionedAttachment = attachment.copyWith(
            caption: body ?? attachment.caption,
          );
          await _sendDemoEmailAttachment(
            chat: chat,
            attachment: captionedAttachment,
            subject: normalizedSubject,
            htmlCaption: htmlCaption,
            quotedStanzaId: quotedStanzaId,
          );
          _scheduleDemoCopiedReply(chat);
        } else {
          await _sendDemoEmailMessage(
            chat: chat,
            body: bodyPayload.text,
            subject: normalizedSubject,
            htmlBody: bodyPayload.htmlBody,
            quotedStanzaId: quotedStanzaId,
          );
        }
        final deltaMsgId = demoNow().millisecondsSinceEpoch;
        for (final target in resolvedTargets) {
          statuses.add(
            FanOutRecipientStatus(
              recipientKey: target.recipientKey,
              requestedTarget: FanOutRecipientTargetSnapshot.fromIntent(target),
              resolvedChat: chat,
              state: FanOutRecipientState.submitted,
              deltaMsgId: deltaMsgId,
            ),
          );
        }
      } catch (error) {
        for (final target in resolvedTargets) {
          statuses.add(
            FanOutRecipientStatus(
              recipientKey: target.recipientKey,
              requestedTarget: FanOutRecipientTargetSnapshot.fromIntent(target),
              resolvedChat: chat,
              state: FanOutRecipientState.notSubmitted,
              error: error,
            ),
          );
        }
      }
    }
    return FanOutSendReport(
      shareId: effectiveShareId,
      statuses: statuses,
      subject: normalizedSubject,
    );
  }

  void _scheduleDemoCopiedReply(Chat chat) {
    if (chat.chatId != DemoChats.contact1Jid) return;
    const delay = Duration(milliseconds: 1500);
    unawaited(
      Future<void>.delayed(delay, () async {
        const generator = Uuid();
        final stanzaId = 'demo-email-${generator.v4()}';
        final db = await _databaseBuilder();
        final timestamp = await _resolveDemoTimestampForChat(
          db: db,
          jid: chat.chatId,
          candidate: demoNow(),
        );
        final message = Message(
          stanzaID: stanzaId,
          originID: stanzaId,
          senderJid: DemoChats.contact1Jid,
          chatId: chat.chatId,
          body: 'Copied',
          timestamp: timestamp,
          encryptionProtocol: EncryptionProtocol.none,
          acked: true,
          received: true,
          displayed: true,
        );
        await db.saveMessage(message);
      }),
    );
  }

  Chat _demoChatForTarget(EmailRecipientIntent target) {
    final address = normalizedAddressValue(target.address);
    if (address == null) {
      throw const FanOutResolveFailedException();
    }
    final sourceChatId = target.sourceChatId?.trim();
    final selectedChatId = sourceChatId != null && sourceChatId.isNotEmpty
        ? sourceChatId
        : address;
    final displayName = target.displayName.trim();
    final String resolvedTitle = displayName.isNotEmpty ? displayName : address;
    return Chat.email(
      chatId: selectedChatId,
      emailAddress: address,
      contactJid: address,
    ).copyWith(title: resolvedTitle, lastChangeTimestamp: demoNow());
  }

  String? _normalizeSubject(String? subject) {
    return sanitizeEmailHeaderValue(
      stripSyntheticForwardSubjectMarker(subject),
    );
  }

  void _validateOutgoingSubject(String? subject) {
    if (!isEmailSubjectWithinLimit(
      stripSyntheticForwardSubjectMarker(subject),
    )) {
      throw const EmailServiceSubjectTooLongException();
    }
  }

  ({String text, String? htmlBody}) _outgoingTextPayload({
    required String? body,
    String? htmlBody,
  }) {
    final normalizedHtml = LegacyShareMarker.stripInjectedToken(htmlBody);
    final trimmedBody = body?.trim() ?? '';
    final htmlText = normalizedHtml == null
        ? ''
        : HtmlContentCodec.toPlainText(normalizedHtml).trim();
    final displayText = trimmedBody.isNotEmpty ? trimmedBody : htmlText;
    final resolvedHtml =
        normalizedHtml ??
        (displayText.isEmpty
            ? null
            : HtmlContentCodec.normalizeHtml(
                HtmlContentCodec.fromPlainText(displayText),
              ));
    return (text: displayText, htmlBody: resolvedHtml);
  }

  ({String subject, String body, String? htmlBody}) _syntheticReplyEnvelope(
    Message quotedMessage, {
    required String body,
    required String? subject,
    required String? htmlBody,
  }) {
    final quotedContent = quotedMessage.replyQuoteParts;
    return _syntheticReplyEnvelopeForContent(
      body: body,
      subject: subject,
      htmlBody: htmlBody,
      quotedBody: quotedContent.body,
      quotedSubject: quotedContent.subject,
      quotedSender: quotedMessage.senderJid,
      timestamp: quotedMessage.timestamp,
    );
  }

  ({String subject, String body, String? htmlBody})
  syntheticEmailDraftReplyEnvelope({
    required String body,
    required String? subject,
    required DraftQuoteTarget quoteTarget,
    Message? quotedMessage,
    String? htmlBody,
  }) {
    final snapshot = quoteTarget.snapshot;
    if (snapshot == null) {
      throw ArgumentError.value(
        quoteTarget,
        'quoteTarget',
        'Missing quote snapshot.',
      );
    }
    Message? matchingMessage;
    if (quotedMessage != null &&
        quotedMessage.senderJid == snapshot.senderJid &&
        quotedMessage.readableParts.body == snapshot.body &&
        quotedMessage.readableParts.subject == snapshot.subject &&
        quotedMessage.isEmailBacked == (quoteTarget.emailMessageId != null)) {
      matchingMessage = quotedMessage;
    }
    final parts = quotedMessage?.retracted == true
        ? (subject: null, body: '')
        : quoteTarget.savedQuoteParts(matchingMessage);
    final timestamp = snapshot.timestamp ?? matchingMessage?.timestamp;
    return _syntheticReplyEnvelopeForContent(
      body: body,
      subject: subject,
      htmlBody: htmlBody,
      quotedBody: parts.body,
      quotedSubject: parts.subject,
      quotedSender: snapshot.senderJid,
      timestamp: timestamp,
    );
  }

  ({String subject, String body, String? htmlBody})
  _syntheticReplyEnvelopeForContent({
    required String body,
    required String? subject,
    required String? htmlBody,
    required String quotedBody,
    required String? quotedSubject,
    required String quotedSender,
    required DateTime? timestamp,
  }) {
    final sender = sanitizeUnicodeControls(quotedSender).value.trim();
    final attribution = timestamp == null
        ? _l10n.emailReplySenderAttribution(sender)
        : _l10n.emailReplyAttribution(
            sender,
            timestamp.toUtc().toIso8601String(),
          );
    final envelope = syntheticReplyEnvelope(
      body: body,
      subject: subject,
      quotedSubject: quotedSubject,
      quotedBody: quotedBody,
      quotedSenderLabel: sender,
      quotedAttribution: attribution,
    );
    final normalizedBody = envelope.body.trim();
    final quotedText = syntheticReplyQuotedText(
      quotedSubject: quotedSubject,
      quotedBody: quotedBody,
    );
    return (
      subject: envelope.subject,
      body: normalizedBody,
      htmlBody: syntheticReplyHtmlBody(
        authoredBody: body,
        htmlBody: htmlBody,
        quotedText: quotedText,
        quotedAttribution: attribution,
      ),
    );
  }

  ({String subject, String body, String? htmlBody, String quotedStanzaId})?
  syntheticEmailReplyEnvelope({
    required String body,
    required String? subject,
    required Message? quotedDraft,
    String? htmlBody,
  }) {
    if (quotedDraft == null) {
      return null;
    }
    final envelope = _syntheticReplyEnvelope(
      quotedDraft,
      body: body,
      subject: subject,
      htmlBody: htmlBody,
    );
    return (
      subject: envelope.subject,
      body: envelope.body,
      htmlBody: envelope.htmlBody,
      quotedStanzaId: quotedDraft.stanzaID,
    );
  }

  String? _normalizeDraftHtml({required String text, String? htmlBody}) {
    return _outgoingTextPayload(body: text, htmlBody: htmlBody).htmlBody;
  }

  EmailAttachment? _draftAttachmentForCore(List<EmailAttachment> attachments) {
    if (attachments.isEmpty) return null;
    return attachments.first;
  }

  int _viewTypeForDraftAttachment(EmailAttachment attachment) {
    if (attachment.isGif) return DeltaMessageType.gif;
    if (attachment.isImage) return DeltaMessageType.image;
    if (attachment.isVideo) return DeltaMessageType.video;
    if (attachment.isAudio) return DeltaMessageType.audio;
    return DeltaMessageType.file;
  }

  Future<ShareContext?> shareContextForMessage(Message message) async {
    final deltaMsgId = message.deltaMsgId;
    final deltaAccountId = message.deltaAccountId;
    if (deltaMsgId == null || deltaAccountId == null) return null;
    try {
      await _ensureReady();
    } on EmailProvisioningException catch (error, stackTrace) {
      _log.fine('Email share context unavailable.', error, stackTrace);
      return null;
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      _log.fine('Email share context unavailable.', error, stackTrace);
      return null;
    } on DeltaSafeException catch (error, stackTrace) {
      _log.fine('Email share context unavailable.', error, stackTrace);
      return null;
    }
    final db = await _databaseBuilder();
    final shareId = await db.getShareIdForDeltaMessage(
      deltaMsgId,
      deltaAccountId: deltaAccountId,
    );
    if (shareId == null) return null;
    final participants = await db.getParticipantsForShare(shareId);
    final participantChatIds = participants
        .where(
          (participant) => participant.role == MessageParticipantRole.recipient,
        )
        .map((participant) => participant.contactJid)
        .toList();
    final chatList = await db.getChatsByIds(participantChatIds);
    final chatByJid = {for (final chat in chatList) chat.chatId: chat};
    final chats = <Chat>[
      for (final participant in participants)
        if (chatByJid[participant.contactJid] != null)
          chatByJid[participant.contactJid]!,
    ];
    final shareRecord = await db.getMessageShareById(shareId);
    return ShareContext(
      shareId: shareId,
      participants: chats,
      subject: shareRecord?.subject,
      originatorDeltaMsgId: shareRecord?.originatorDcMsgId,
      participantCount: shareRecord?.participantCount,
    );
  }

  Future<List<EmailAttachment>> attachmentsForMessage(Message message) async {
    final messageId = message.stanzaID;
    await _ensureReady();
    final db = await _databaseBuilder();
    final metadataIds = <String>[];
    if (messageId.isNotEmpty) {
      var attachments = await db.getMessageAttachments(
        messageId,
        chatId: message.chatId,
      );
      if (attachments.isNotEmpty) {
        final transportGroupId = attachments.first.transportGroupId?.trim();
        if (transportGroupId != null && transportGroupId.isNotEmpty) {
          attachments = await db.getMessageAttachmentsForGroup(
            transportGroupId,
            chatId: message.chatId,
          );
        }
        final ordered = attachments.whereType<MessageAttachmentData>().toList(
          growable: false,
        )..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
        for (final attachment in ordered) {
          metadataIds.add(attachment.fileMetadataId);
        }
      }
    }
    if (metadataIds.isEmpty) {
      final fallbackId = message.fileMetadataID;
      if (fallbackId != null && fallbackId.isNotEmpty) {
        metadataIds.add(fallbackId);
      }
    }
    final orderedIds = LinkedHashSet<String>.from(metadataIds);
    if (orderedIds.isEmpty) return const [];
    final attachments = <EmailAttachment>[];
    final metadataList = await db.getFileMetadataForIds(orderedIds);
    final metadataById = {
      for (final metadata in metadataList) metadata.id: metadata,
    };
    for (final metadataId in orderedIds) {
      final metadata = metadataById[metadataId];
      final path = metadata?.path;
      if (metadata == null || path == null || path.isEmpty) {
        continue;
      }
      final file = File(path);
      if (!await file.exists()) {
        continue;
      }
      final size = metadata.sizeBytes ?? await file.length();
      attachments.add(
        EmailAttachment(
          path: path,
          fileName: metadata.filename,
          sizeBytes: size,
          mimeType: metadata.mimeType,
          width: metadata.width,
          height: metadata.height,
          metadataId: metadata.id,
        ),
      );
    }
    return attachments;
  }

  Future<EmailAttachment?> attachmentForMessage(Message message) async {
    final attachments = await attachmentsForMessage(message);
    return attachments.isEmpty ? null : attachments.first;
  }

  Future<EmailSubmissionResult> sendToAddress({
    required String accountAddress,
    required String address,
    String? displayName,
    required String body,
    String? subject,
  }) => _prepareSubmission(() async {
    final submissionSession = _captureSubmissionSession();
    _validateOutgoingSubject(subject);
    final chat = await ensureChatForAccountAddress(
      accountAddress: accountAddress,
      address: address,
      displayName: displayName,
      provisional: true,
    );
    if (!sameNormalizedAddressValue(chat.accountJid, accountAddress) ||
        !sameNormalizedAddressValue(chat.peerJid, address)) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    _requireCurrentSubmissionSession(submissionSession);
    return sendMessage(chatId: chat.chatId, body: body, subject: subject);
  });

  Future<void> handleNetworkAvailable() =>
      _enqueueNetworkTransition(_EmailNetworkTransition.available);

  Future<void> handleForegroundResumeNetworkAvailable() =>
      _enqueueNetworkTransition(
        _EmailNetworkTransition.foregroundResumeAvailable,
      );

  Future<void> handleNetworkLost() =>
      _enqueueNetworkTransition(_EmailNetworkTransition.lost);

  Future<void> _enqueueNetworkTransition(
    _EmailNetworkTransition transition,
  ) async {
    if (!_canProcessNetworkTransition) {
      _pendingNetworkTransition = null;
      return;
    }
    _setPendingNetworkTransition(transition);
    await _networkTransitionQueue.run(() async {
      if (!_canProcessNetworkTransition) {
        _pendingNetworkTransition = null;
        return;
      }
      final pending = _pendingNetworkTransition;
      _pendingNetworkTransition = null;
      if (pending == null) return;
      await _runNetworkTransition(pending);
    });
  }

  void _setPendingNetworkTransition(_EmailNetworkTransition transition) {
    if (transition == _EmailNetworkTransition.foregroundResumeAvailable) {
      if (_pendingNetworkTransition == _EmailNetworkTransition.lost) {
        return;
      }
      if (_activeNetworkTransition == _EmailNetworkTransition.lost &&
          _pendingNetworkTransition != _EmailNetworkTransition.available) {
        return;
      }
    }
    if (_pendingNetworkTransition ==
            _EmailNetworkTransition.foregroundResumeAvailable &&
        transition == _EmailNetworkTransition.available) {
      return;
    }
    _pendingNetworkTransition = transition;
  }

  Future<void> _runNetworkTransition(_EmailNetworkTransition transition) async {
    if (!_canProcessNetworkTransition) {
      return;
    }
    _activeNetworkTransition = transition;
    try {
      switch (transition) {
        case _EmailNetworkTransition.lost:
          await _handleNetworkLost();
        case _EmailNetworkTransition.available:
          await _handleNetworkAvailable(
            _EmailReconnectRestartPolicy.offlineOnly,
          );
        case _EmailNetworkTransition.foregroundResumeAvailable:
          await _handleNetworkAvailable(
            _EmailReconnectRestartPolicy.foregroundResume,
          );
      }
    } on EmailServiceStoppingException {
      return;
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      _log.fine(
        'Email network transition cancelled because the Delta worker stopped.',
        error,
        stackTrace,
      );
    } on DeltaSafeException catch (error, stackTrace) {
      _log.fine(
        'Email network transition failed in Delta core.',
        error,
        stackTrace,
      );
    } finally {
      if (_activeNetworkTransition == transition) {
        _activeNetworkTransition = null;
      }
    }
  }

  Future<void> _notifyTransportNetworkAvailable() =>
      _networkSignalQueue.run(_transport.notifyNetworkAvailable);

  Future<void> _notifyTransportNetworkLost() =>
      _networkSignalQueue.run(_transport.notifyNetworkLost);

  Future<void> _handleNetworkAvailable(
    _EmailReconnectRestartPolicy restartPolicy, {
    bool forHomeRefresh = false,
    Stopwatch? recoveryClock,
  }) async {
    final generation = _credentialSession.generation;
    final traceId = _nextTraceId('email.networkAvailable');
    final stopwatch = Stopwatch()..start();
    _traceEmailOperation(
      'email.networkAvailable',
      'start',
      id: traceId,
      fields: <String, Object?>{
        'policy': restartPolicy.name,
        'runtime': _runtimePhase.name,
        'hasReconnectContext': hasInMemoryReconnectContext,
        'ioRunning': _transport.isIoRunning,
      },
    );
    if (!_canProcessNetworkTransition) {
      _traceEmailOperation(
        'email.networkAvailable',
        'skip',
        id: traceId,
        fields: <String, Object?>{
          'reason': 'cannotProcessNetworkTransition',
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return;
    }
    if (_databasePrefix == null || _databasePassphrase == null) {
      _traceEmailOperation(
        'email.networkAvailable',
        'skip',
        id: traceId,
        fields: <String, Object?>{
          'reason': 'missingDatabaseRuntime',
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return;
    }
    final startWatch = Stopwatch()..start();
    await ensureEventChannelActive();
    _traceEmailOperation(
      'email.networkAvailable.ensureEventChannelActive',
      'end',
      id: traceId,
      fields: <String, Object?>{'elapsedMs': startWatch.elapsedMilliseconds},
    );
    final notifyWatch = Stopwatch()..start();
    await _notifyTransportNetworkAvailable();
    _scheduleSentPoll(Duration.zero);
    _traceEmailOperation(
      'email.networkAvailable.notifyTransport',
      'end',
      id: traceId,
      fields: <String, Object?>{'elapsedMs': notifyWatch.elapsedMilliseconds},
    );
    final bootstrapWatch = Stopwatch()..start();
    await _bootstrapActiveAccountIfNeeded(
      projectUnread:
          forHomeRefresh ||
          restartPolicy != _EmailReconnectRestartPolicy.foregroundResume,
    );
    _traceEmailOperation(
      'email.networkAvailable.bootstrap',
      'end',
      id: traceId,
      fields: <String, Object?>{
        'elapsedMs': bootstrapWatch.elapsedMilliseconds,
      },
    );
    final catchUpWatch = Stopwatch()..start();
    if (!forHomeRefresh) {
      if (restartPolicy == _EmailReconnectRestartPolicy.foregroundResume) {
        await _runForegroundResumeCatchUp(parentTraceId: traceId);
      } else {
        await _runReconnectCatchUp(parentTraceId: traceId);
      }
    }
    _traceEmailOperation(
      'email.networkAvailable.catchUp',
      'end',
      id: traceId,
      fields: <String, Object?>{
        'policy': restartPolicy.name,
        'elapsedMs': catchUpWatch.elapsedMilliseconds,
      },
    );
    _startImapSyncLoop();
    final connectivityWatch = Stopwatch()..start();
    final connectivity = await _refreshConnectivityState(
      source: _EmailSyncSource.networkAvailable,
      recoveryClock: recoveryClock,
    );
    _traceEmailOperation(
      'email.networkAvailable.connectivity',
      'end',
      id: traceId,
      fields: <String, Object?>{
        'elapsedMs': connectivityWatch.elapsedMilliseconds,
      },
    );
    if (generation == _credentialSession.generation &&
        _shouldScheduleReconnectRestart(
          connectivity: connectivity,
          restartPolicy: restartPolicy,
        )) {
      if (forHomeRefresh) {
        await _scheduleReconnectRestart(
          restartPolicy,
          recoveryClock: recoveryClock,
        );
      } else {
        fireAndForget(
          () => _scheduleReconnectRestart(restartPolicy),
          operationName: 'EmailService.reconnectRestart',
        );
      }
    }
    _traceEmailOperation(
      'email.networkAvailable',
      'end',
      id: traceId,
      fields: <String, Object?>{'elapsedMs': stopwatch.elapsedMilliseconds},
    );
  }

  Future<void> _handleNetworkLost() async {
    if (!_canProcessNetworkTransition) {
      return;
    }
    _stopImapSyncLoop();
    _applyDeviceNetworkLostState(source: _EmailSyncSource.networkLost);
    if (_databasePrefix == null || _databasePassphrase == null) {
      return;
    }
    await _notifyTransportNetworkLost();
  }

  Future<bool> performBackgroundFetch({
    Duration timeout = _imapSyncFetchTimeout,
  }) {
    final active = _backgroundFetchInFlight;
    if (active != null) {
      _traceEmailOperation(
        'email.backgroundFetch',
        'coalesced',
        fields: <String, Object?>{'timeout': timeout},
      );
      return active;
    }
    final traceId = _nextTraceId('email.backgroundFetch');
    final epoch = _deltaOperationQueueEpoch;
    final task = _backgroundFetchQueue.run(() async {
      if (epoch != _deltaOperationQueueEpoch) return false;
      return _performBackgroundFetchExclusive(
        timeout: timeout,
        traceId: traceId,
      );
    });
    _backgroundFetchInFlight = task;
    return task.whenComplete(() {
      if (identical(_backgroundFetchInFlight, task)) {
        _backgroundFetchInFlight = null;
      }
    });
  }

  Future<bool> _performBackgroundFetchExclusive({
    required Duration timeout,
    required String traceId,
  }) async {
    final stopwatch = Stopwatch()..start();
    _traceEmailOperation(
      'email.backgroundFetch',
      'start',
      id: traceId,
      fields: <String, Object?>{
        'timeout': timeout,
        'runtime': _runtimePhase.name,
        'ioRunning': _transport.isIoRunning,
      },
    );
    if (_nativeCleanupPending || _blocksRuntimeReentry || !hasActiveSession) {
      _traceEmailOperation(
        'email.backgroundFetch',
        'skip',
        id: traceId,
        fields: <String, Object?>{
          'reason': 'runtimeBlocked',
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return false;
    }
    if (_databasePrefix == null || _databasePassphrase == null) {
      _traceEmailOperation(
        'email.backgroundFetch',
        'skip',
        id: traceId,
        fields: <String, Object?>{
          'reason': 'missingDatabaseRuntime',
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return false;
    }
    final epoch = _deltaOperationQueueEpoch;
    try {
      final accountIds = await _openRuntimeAccountSessions();
      await _applyNormalExistingHistoryImportPolicy(accountIds: accountIds);
      if (epoch != _deltaOperationQueueEpoch || _blocksRuntimeReentry) {
        return false;
      }
      final result = await _transport.performBackgroundFetch(timeout);
      _traceEmailOperation(
        'email.backgroundFetch',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'result': result,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return result &&
          epoch == _deltaOperationQueueEpoch &&
          !_blocksRuntimeReentry;
    } on EmailServiceStoppingException {
      return false;
    } on Exception catch (error) {
      _traceEmailOperation(
        'email.backgroundFetch',
        'error',
        id: traceId,
        fields: <String, Object?>{
          'result': error.runtimeType,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      rethrow;
    }
  }

  Future<void> syncContactsFromCore() async {
    if (!hasActiveSession || _blocksRuntimeReentry) {
      return;
    }
    _cancelContactsSyncTimer();
    await _contactsSyncQueue.run(_syncContactsFromCore);
  }

  Future<void> _syncContactsFromCore() async {
    if (!await _ensureBackgroundSyncReady()) {
      return;
    }
    final accountId = await _principalDeltaAccountId();
    final contactIds = await _transport.getContactIds(
      flags: _deltaContactListFlags,
      accountId: accountId,
    );
    if (!_acceptsRuntimeWork || _blocksRuntimeReentry) {
      return;
    }
    final contacts = await _hydrateContactsByIds(
      contactIds,
      accountId: accountId,
    );
    if (!_acceptsRuntimeWork || _blocksRuntimeReentry) {
      return;
    }
    await _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      final savedContacts = <Contact>[];
      final contactsByAddress = <String, DeltaContact>{};

      for (final contact in contacts) {
        final address = contact.address;
        if (address == null || address.trim().isEmpty) {
          continue;
        }
        final normalized = normalizedAddressValueOrEmpty(address);
        if (normalized.isEmpty) {
          continue;
        }
        final nativeId = '$_deltaContactIdPrefix${contact.id}';
        savedContacts.add(
          Contact.address(
            nativeID: nativeId,
            address: normalized,
            displayName: contact.name?.trim(),
            transport: MessageTransport.email,
          ),
        );
        contactsByAddress.putIfAbsent(normalized, () => contact);
      }

      await db.replaceContacts(savedContacts);
      await _syncEmailChatMetadata(
        db: db,
        contactsByAddress: contactsByAddress,
      );
    });
  }

  Future<void> refreshChatlistFromCore({
    String source = 'explicit',
    bool force = false,
    int? accountId,
    bool allowExistingHistoryImportProjection = false,
  }) async {
    final caller = _traceCaller(StackTrace.current);
    final retryRecipientMetadata =
        source == 'explicit' ||
        source == _EmailCatchUpReason.homeUnreadRefresh.name ||
        source == _EmailCatchUpReason.homeHistoryRefresh.name;
    final epoch = _deltaOperationQueueEpoch;
    final activeRefresh =
        _chatlistRefreshTasks[accountId] ?? _chatlistRefreshTasks[null];
    if (activeRefresh != null) {
      _traceEmailOperation(
        'email.chatlistRefresh',
        'coalesced',
        fields: <String, Object?>{
          'source': source,
          'accountId': accountId,
          'caller': caller,
        },
      );
      await activeRefresh;
      if (retryRecipientMetadata) {
        await _retryStoredRecipientMetadata(epoch: epoch, accountId: accountId);
      }
      return;
    }
    final forceProjection = force || source == 'explicit';
    if (!forceProjection &&
        _pendingSubmissionRecords.isEmpty &&
        _hasRecentChatlistRefreshCovering(accountId: accountId)) {
      _traceEmailOperation(
        'email.chatlistRefresh',
        'skip',
        fields: <String, Object?>{
          'source': source,
          'accountId': accountId,
          'reason': 'recentSnapshot',
          'caller': caller,
        },
      );
      if (retryRecipientMetadata) {
        await _retryStoredRecipientMetadata(epoch: epoch, accountId: accountId);
      }
      return;
    }
    final traceId = _nextTraceId('email.chatlistRefresh');
    final task = _chatlistSyncQueue.run(() async {
      if (epoch != _deltaOperationQueueEpoch) return;
      final stopwatch = Stopwatch()..start();
      try {
        _traceEmailOperation(
          'email.chatlistRefresh',
          'start',
          id: traceId,
          fields: <String, Object?>{
            'source': source,
            'runtime': _runtimePhase.name,
            'hasSession': hasActiveSession,
            'force': forceProjection,
            'accountId': accountId,
            'caller': caller,
          },
        );
        if (!await _ensureBackgroundSyncReady() ||
            epoch != _deltaOperationQueueEpoch) {
          _traceEmailOperation(
            'email.chatlistRefresh',
            'skip',
            id: traceId,
            fields: <String, Object?>{
              'source': source,
              'accountId': accountId,
              'reason': 'backgroundSyncNotReady',
              'elapsedMs': stopwatch.elapsedMilliseconds,
            },
          );
          return;
        }
        await _refreshChatlistSnapshotOnMain(
          accountId: accountId,
          retryRecipientMetadata: retryRecipientMetadata,
          allowExistingHistoryImportProjection:
              allowExistingHistoryImportProjection,
        );
        if (epoch != _deltaOperationQueueEpoch) return;
        await _retrySubmissionRecords(accountId: accountId);
        _traceEmailOperation(
          'email.chatlistRefresh',
          'end',
          id: traceId,
          fields: <String, Object?>{
            'source': source,
            'accountId': accountId,
            'elapsedMs': stopwatch.elapsedMilliseconds,
          },
        );
      } on Exception catch (error) {
        _traceEmailOperation(
          'email.chatlistRefresh',
          'error',
          id: traceId,
          fields: <String, Object?>{
            'source': source,
            'result': error.runtimeType,
            'elapsedMs': stopwatch.elapsedMilliseconds,
          },
        );
        rethrow;
      }
    });
    _chatlistRefreshTasks[accountId] = task;
    try {
      await task;
    } finally {
      if (identical(_chatlistRefreshTasks[accountId], task)) {
        _chatlistRefreshTasks.remove(accountId);
      }
    }
    if (epoch != _deltaOperationQueueEpoch) return;
    await _refreshEmailHistoryImportPromptStatus();
  }

  bool _hasRecentChatlistRefreshCovering({required int? accountId}) {
    final completedAt = _lastChatlistRefreshCompletedAt;
    if (completedAt == null) {
      return false;
    }
    final completedAccountId = _lastChatlistRefreshCompletedAccountId;
    if (completedAccountId != null && completedAccountId != accountId) {
      return false;
    }
    return DateTime.timestamp().difference(completedAt) <
        _chatlistRefreshRecentSuppressionWindow;
  }

  void _recordChatlistRefreshCompleted({required int? accountId}) {
    _lastChatlistRefreshCompletedAt = DateTime.timestamp();
    _lastChatlistRefreshCompletedAccountId = accountId;
  }

  Future<void> syncInboxAndSent() async {
    await _requestEmailCatchUp(_EmailCatchUpReason.syncInboxAndSent);
  }

  Future<bool> recoverForHomeRefresh({required String jid}) async {
    if (kEnableDemoChats) return true;
    final scope = _scopeForJid(jid);
    final generation = _credentialSession.generation;
    final epoch = _xmppSessionEpochProvider?.call();
    bool isCurrent() =>
        generation == _credentialSession.generation &&
        epoch == _xmppSessionEpochProvider?.call() &&
        (_xmppSelfJidProvider == null ||
            sameNormalizedAddressValue(_xmppSelfJidProvider.call(), jid)) &&
        !_nativeCleanupPending &&
        _runtimePhase != _EmailRuntimePhase.disposing;
    if (!isCurrent() || scope.isEmpty) return false;
    final retryStop = _runtimePhase == _EmailRuntimePhase.stopFailed;
    try {
      final deferred = _deferredSetup;
      if (deferred != null && deferred.scope == scope) {
        await deferred.completion.timeout(_foregroundFetchTimeout);
      }
      await _provisioningQueue.pending.timeout(_foregroundFetchTimeout);
      await _reconnectRestartQueue.pending;
      await _stopFuture;
      if (!isCurrent()) return false;
      if (_accountMutationRestore != null) {
        _applyDeviceNetworkLostState(source: _EmailSyncSource.reconnectRestart);
        return false;
      }
      if (_runtimePhase == _EmailRuntimePhase.stopFailed) {
        if (!retryStop || _activeCredentialScope != scope) return false;
        await _stopRuntime();
        if (!isCurrent()) return false;
        await start();
      }
      if (!isCurrent()) return false;
      await retryUnfinishedSetup(jid: jid);
      if (!isCurrent() ||
          !await canReconnectConfiguredSession(jid: jid) ||
          !isCurrent()) {
        return false;
      }
      final wait = Stopwatch()..start();
      await _handleNetworkAvailable(
        _EmailReconnectRestartPolicy.foregroundResume,
        forHomeRefresh: true,
        recoveryClock: wait,
      );
      if (!isCurrent() || _blocksRuntimeReentry) return false;
      do {
        final connectivity = await _refreshConnectivityState(
          source: _EmailSyncSource.reconnectRestart,
          recoveryCompleted: true,
          recoveryClock: wait.elapsed < _foregroundFetchTimeout ? wait : null,
        );
        if (!isCurrent()) return false;
        if (connectivity != null && connectivity >= _connectivityWorkingMin) {
          return true;
        }
        if (wait.elapsed >= _foregroundFetchTimeout) break;
        await _waitForReconnect(wait);
      } while (isCurrent() &&
          !_blocksRuntimeReentry &&
          wait.elapsed < _foregroundFetchTimeout);
    } on Exception catch (error, stackTrace) {
      _log.fine('Email transport recovery failed.', error, stackTrace);
    }
    if (isCurrent() && _syncState.status != EmailSyncStatus.error) {
      _applyDeviceNetworkLostState(source: _EmailSyncSource.reconnectRestart);
    }
    return false;
  }

  Future<bool> refreshUnreadForHomeRefresh() async {
    if (!hasActiveSession) {
      return true;
    }
    try {
      return await _refreshHomeEmailSnapshot(source: 'homeUnreadRefresh');
    } on Exception catch (error, stackTrace) {
      _log.fine('Email unread sync failed.', error, stackTrace);
      return false;
    }
  }

  Future<bool> refreshAccountMessages(String address) async {
    final epoch = _deltaOperationQueueEpoch;
    try {
      final binding = await _accountBindingForAddress(address);
      final fetched = await _backgroundFetchQueue.run(() async {
        if (epoch != _deltaOperationQueueEpoch ||
            !await _ensureBackgroundSyncReady() ||
            epoch != _deltaOperationQueueEpoch) {
          return false;
        }
        await _applyNormalExistingHistoryImportPolicy(
          accountIds: [binding.deltaAccountId],
        );
        if (epoch != _deltaOperationQueueEpoch || _blocksRuntimeReentry) {
          return false;
        }
        return _transport.performAccountFetch(
          _foregroundFetchTimeout,
          accountId: binding.deltaAccountId,
        );
      });
      if (!fetched || epoch != _deltaOperationQueueEpoch) return false;
      await refreshChatlistFromCore(
        force: true,
        accountId: binding.deltaAccountId,
      );
      return epoch == _deltaOperationQueueEpoch;
    } on TimeoutException {
      return false;
    } on EmailProvisioningException {
      return false;
    } on DeltaChatException {
      return false;
    } on DeltaSafeException {
      return false;
    } on EmailDeltaWorkerRuntimeException {
      return false;
    }
  }

  Future<bool> refreshHistoryForHomeRefresh() async {
    if (!hasActiveSession) {
      return true;
    }
    try {
      return await _refreshHomeEmailSnapshot(source: 'homeHistoryRefresh');
    } on Exception {
      _log.fine('Email background sync failed.');
      return false;
    }
  }

  Future<bool> _refreshHomeEmailSnapshot({required String source}) async {
    final epoch = _deltaOperationQueueEpoch;
    final reason = source == 'homeHistoryRefresh'
        ? _EmailCatchUpReason.homeHistoryRefresh
        : _EmailCatchUpReason.homeUnreadRefresh;
    final result = await _requestEmailCatchUp(reason);
    if (epoch != _deltaOperationQueueEpoch || !_acceptsRuntimeWork) {
      return false;
    }
    await _repairLocalEmailChatSummariesBestEffort();
    await _retryStoredRecipientMetadata(epoch: epoch);
    return result.fetched && result.projected;
  }

  Future<void> _retryStoredRecipientMetadata({
    required int epoch,
    int? accountId,
  }) async {
    bool current() =>
        epoch == _deltaOperationQueueEpoch && _canProcessDeltaWork;
    if (!current()) return;
    final accountIds = await _deltaAccountIdsForScope(accountId);
    for (final id in accountIds) {
      if (!current()) return;
      fireAndForget(
        () => _deltaConsumerForAccount(id).hydrateStoredRecipientMetadata(
          retryUnavailable: true,
          isCurrent: current,
        ),
        operationName: 'EmailService.retryStoredRecipientMetadata',
      );
    }
  }

  Future<void> _repairLocalEmailChatSummariesBestEffort({
    int? accountId,
    bool Function()? isStillRelevant,
  }) async {
    if (isStillRelevant?.call() == false) {
      return;
    }
    try {
      await _repairLocalEmailChatSummaries(
        accountId: accountId,
        isStillRelevant: isStillRelevant,
      );
    } on Exception catch (error, stackTrace) {
      _log.fine('Email chat summary repair failed.', error, stackTrace);
    }
  }

  Future<void> _repairLocalEmailChatSummaries({
    int? accountId,
    bool Function()? isStillRelevant,
  }) async {
    await _trackAppDatabaseOperation(() async {
      if (isStillRelevant?.call() == false) {
        return;
      }
      final db = await _databaseBuilder();
      await for (final page in db.staleEmailChatIdPages(accountId: accountId)) {
        if (isStillRelevant?.call() == false) return;
        for (final chatId in page) {
          try {
            await db.repairChatSummaryFromMessages(chatId);
          } on Exception catch (error, stackTrace) {
            _log.fine(
              'Email chat summary repair failed for $chatId.',
              error,
              stackTrace,
            );
          }
          if (isStillRelevant?.call() == false) return;
        }
      }
    });
  }

  Future<bool> syncContactsForHomeRefresh() async {
    if (!hasActiveSession) {
      return true;
    }
    try {
      await syncContactsFromCore();
      return true;
    } on Exception {
      _log.fine('Email contact sync failed.');
      return false;
    }
  }

  Future<bool> syncSessionState({required String jid}) async {
    if (!await recoverForHomeRefresh(jid: jid)) {
      return false;
    }
    final blocklistSynced = await _runBestEffortSessionSync(
      _reconcileEmailBlocklistCoreState,
    );
    final results = await Future.wait<bool>([
      _runBestEffortSessionSync(syncContactsForHomeRefresh),
      _runBestEffortSessionSync(refreshHistoryForHomeRefresh),
    ]);
    return blocklistSynced && results.every((result) => result);
  }

  Future<bool> _runBestEffortSessionSync(
    Future<bool> Function() operation,
  ) async {
    try {
      return await operation();
    } on Exception {
      return false;
    }
  }

  Future<EmailCoreBlockStateResult> applyEmailBlocklistCoreState({
    required String address,
    required bool blocked,
  }) async {
    final normalized = normalizedAddressValueOrEmpty(address);
    final rule = EmailBlockRule.fromId(normalized);
    if (rule == null || !rule.sender.isValidEmailAddress) {
      throw const EmailServiceMissingAddressException();
    }
    final generation = _credentialSession.generation;
    return _emailBlocklistCoreStateQueue.run(() async {
      if (generation != _credentialSession.generation) {
        return EmailCoreBlockStateResult.deferred;
      }
      final db = await _databaseBuilder();
      final currentBlocked = await db.isEmailAddressBlocked(normalized);
      if (generation != _credentialSession.generation) {
        return EmailCoreBlockStateResult.deferred;
      }
      if (currentBlocked != blocked) {
        return EmailCoreBlockStateResult.superseded;
      }
      final revision = blocked
          ? null
          : (await db.pendingEmailUnblocks())[normalized];
      final EmailCoreBlockStateResult result;
      try {
        result = await _applyEmailBlocklistCoreState(
          rule: rule,
          blocked: blocked,
          generation: generation,
          bindings: await _emailBlocklistAccounts(
            generation: generation,
            transport: _transport,
          ),
        );
      } on EmailServiceException {
        return EmailCoreBlockStateResult.deferred;
      } on DeltaChatException {
        return EmailCoreBlockStateResult.deferred;
      } on DeltaSafeException {
        return EmailCoreBlockStateResult.deferred;
      } on EmailDeltaWorkerRuntimeException {
        return EmailCoreBlockStateResult.deferred;
      }
      if (generation != _credentialSession.generation) {
        return EmailCoreBlockStateResult.deferred;
      }
      final stillBlocked = await db.isEmailAddressBlocked(normalized);
      if (generation != _credentialSession.generation) {
        return EmailCoreBlockStateResult.deferred;
      }
      if (stillBlocked != blocked) return EmailCoreBlockStateResult.superseded;
      if (result == EmailCoreBlockStateResult.applied && revision != null) {
        await db.confirmEmailUnblock(normalized, revision);
      }
      return result;
    });
  }

  bool _emailBlocklistSessionIsCurrent(
    int generation,
    EmailDeltaRuntime transport,
  ) =>
      generation == _credentialSession.generation &&
      identical(transport, _transport) &&
      _acceptsRuntimeWork &&
      !_nativeCleanupPending &&
      !_blocksRuntimeReentry;

  Future<({List<_EmailAccountBinding> accounts, bool complete})>
  _emailBlocklistAccounts({
    required int generation,
    required EmailDeltaRuntime transport,
  }) async {
    bool isCurrent() => _emailBlocklistSessionIsCurrent(generation, transport);
    final accounts = <_EmailAccountBinding>[];
    if (!isCurrent()) return (accounts: accounts, complete: false);
    final principalAddress = normalizedAddressValue(_activeAccount?.address);
    final principalAccountId = principalDeltaAccountId;
    if (principalAddress == null || principalAccountId == null) {
      return (accounts: accounts, complete: false);
    }
    final addresses = {
      principalAddress,
      for (final account in _externalAccounts.accounts) account.address,
    };
    final found = <String>{};
    final accountIds = _usableDeltaAccountIds(await transport.accountIds());
    var complete = true;
    for (final accountId in accountIds) {
      if (!isCurrent()) return (accounts: accounts, complete: false);
      try {
        await transport.ensureAccountSession(accountId);
        if (!isCurrent()) return (accounts: accounts, complete: false);
        final pendingLink = await transport.getCoreConfig(
          ExternalEmailProvider.pendingLinkConfigKey,
          accountId: accountId,
        );
        if (!isCurrent()) return (accounts: accounts, complete: false);
        if (pendingLink == '1') continue;
        final address = EmailBlockRule.validatedMailbox(
          await transport.getCoreConfig(
            _deltaAccountAddressConfigKey,
            accountId: accountId,
          ),
        );
        if (!isCurrent()) return (accounts: accounts, complete: false);
        if (address == null) {
          complete = false;
          continue;
        }
        if ((address == principalAddress) !=
            (accountId == principalAccountId)) {
          throw StateError(
            'Principal email blocklist account identity disagrees.',
          );
        }
        if (!found.add(address)) {
          throw StateError('Ambiguous email blocklist account identity.');
        }
        final configured = await transport.isConfigured(accountId: accountId);
        if (!isCurrent()) return (accounts: accounts, complete: false);
        if (!configured) {
          complete = false;
          continue;
        }
        accounts.add(
          _EmailAccountBinding(address: address, deltaAccountId: accountId),
        );
      } on EmailServiceException {
        complete = false;
      } on DeltaChatException {
        complete = false;
      } on DeltaSafeException {
        complete = false;
      } on EmailDeltaWorkerRuntimeException {
        complete = false;
      }
    }
    return (
      accounts: accounts,
      complete: isCurrent() && complete && found.containsAll(addresses),
    );
  }

  Future<EmailCoreBlockStateResult> _applyEmailBlocklistCoreState({
    required EmailBlockRule rule,
    required bool blocked,
    required int generation,
    required ({List<_EmailAccountBinding> accounts, bool complete}) bindings,
  }) async {
    final transport = _transport;
    bool isCurrent() => _emailBlocklistSessionIsCurrent(generation, transport);
    final mailbox = rule.mailbox;
    final accounts = bindings.accounts.where(
      (account) => mailbox == null || mailbox == account.address,
    );
    var result = (mailbox == null ? bindings.complete : accounts.isNotEmpty)
        ? EmailCoreBlockStateResult.applied
        : EmailCoreBlockStateResult.deferred;
    for (final account in accounts) {
      if (!isCurrent()) return EmailCoreBlockStateResult.deferred;
      final db = await _databaseBuilder();
      final currentBlocked = await db.isEmailAddressBlocked(rule.id);
      if (!isCurrent()) return EmailCoreBlockStateResult.deferred;
      if (currentBlocked != blocked) {
        return EmailCoreBlockStateResult.superseded;
      }
      final scoped = EmailBlockRule.forMailbox(account.address, rule.sender);
      final effectiveBlock =
          blocked ||
          (rule.mailbox == null
              ? scoped != null && await db.isEmailAddressBlocked(scoped.id)
              : await db.isEmailAddressBlocked(rule.sender));
      if (!isCurrent()) return EmailCoreBlockStateResult.deferred;
      try {
        final applied = await _guardDeltaOperation(
          operation: 'apply email blocklist',
          body: () => effectiveBlock
              ? transport.blockContact(
                  rule.sender,
                  accountId: account.deltaAccountId,
                )
              : transport.unblockContact(
                  rule.sender,
                  accountId: account.deltaAccountId,
                ),
        );
        if (!applied) result = EmailCoreBlockStateResult.deferred;
      } on EmailServiceException {
        result = EmailCoreBlockStateResult.deferred;
      } on DeltaChatException {
        result = EmailCoreBlockStateResult.deferred;
      } on EmailDeltaWorkerRuntimeException {
        result = EmailCoreBlockStateResult.deferred;
      }
    }
    return isCurrent() ? result : EmailCoreBlockStateResult.deferred;
  }

  Future<void> applyEmailBlocklistSyncUpdate(
    EmailBlocklistSyncUpdate update,
  ) async {
    final normalized = normalizedAddressValueOrEmpty(update.address);
    if (EmailBlockRule.fromId(normalized)?.sender.isValidEmailAddress != true) {
      return;
    }
    await applyEmailBlocklistCoreState(
      address: normalized,
      blocked: update.blocked,
    );
  }

  Future<bool> _reconcileEmailBlocklistCoreState() {
    final generation = _credentialSession.generation;
    final transport = _transport;
    bool current() => _emailBlocklistSessionIsCurrent(generation, transport);
    return _emailBlocklistCoreStateQueue.run(() async {
      if (!hasActiveSession || !current()) return false;
      final db = await _databaseBuilder();
      final persisted = await db.getEmailBlocklist();
      final unblocks = await db.pendingEmailUnblocks();
      final targets = {
        for (final entry in persisted)
          if (entry.rule.sender.isValidEmailAddress) entry.ruleId: true,
        for (final address in unblocks.keys)
          if (EmailBlockRule.fromId(address)?.sender.isValidEmailAddress ==
              true)
            address: false,
      };
      if (!current()) return false;
      try {
        final bindings = await _emailBlocklistAccounts(
          generation: generation,
          transport: transport,
        );
        final localMailboxes = {
          for (final account in bindings.accounts) account.address,
        };
        var complete = bindings.complete;
        for (final target in targets.entries) {
          if (!current()) return false;
          final rule = EmailBlockRule.fromId(target.key)!;
          if (rule.mailbox != null && !localMailboxes.contains(rule.mailbox)) {
            continue;
          }
          final result = await _applyEmailBlocklistCoreState(
            rule: rule,
            blocked: target.value,
            generation: generation,
            bindings: bindings,
          );
          if (!current()) return false;
          if (result != EmailCoreBlockStateResult.applied) {
            complete = false;
            continue;
          }
          final revision = unblocks[target.key];
          if (revision != null) {
            await db.confirmEmailUnblock(target.key, revision);
          }
        }
        return complete && current();
      } on EmailServiceException {
        return false;
      } on DeltaChatException {
        return false;
      } on DeltaSafeException {
        return false;
      } on EmailDeltaWorkerRuntimeException {
        return false;
      }
    });
  }

  Future<void> _syncEmailChatMetadata({
    required XmppDatabase db,
    required Map<String, DeltaContact> contactsByAddress,
  }) async {
    final addresses = contactsByAddress.keys.toList(growable: false);
    if (addresses.isEmpty) return;
    final chats = await db.getChatsByIds(addresses);
    final chatByJid = {for (final chat in chats) chat.chatId: chat};
    for (final entry in contactsByAddress.entries) {
      final address = entry.key;
      final contact = entry.value;
      final chat = chatByJid[address];
      if (chat == null) {
        continue;
      }
      final trimmedName = contact.name?.trim();
      final updated = chat.copyWith(
        title: trimmedName?.isNotEmpty == true ? trimmedName! : chat.title,
        contactID: address,
        contactJid: address,
        emailAddress: address,
      );
      if (updated != chat) {
        await db.updateChat(
          chatId: chat.chatId,
          changes: ChatsCompanion(
            title: trimmedName?.isNotEmpty == true
                ? Value(trimmedName!)
                : const Value.absent(),
            contactID: Value(address),
            contactJid: Value(address),
            emailAddress: Value(address),
          ),
        );
      }
    }
  }

  Future<void> importExistingEmailHistory({bool force = false}) async {
    final address = _activeAccount?.address;
    if (address == null) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    await importInboxHistory(address, HistoryImports.defaultLimit);
  }

  Future<void> importInboxHistory(
    String address,
    int limit, {
    String? sentFolder,
    String? confirmAlias,
    bool chooseSentFolder = false,
  }) {
    final principal = principalDeltaAccountId;
    if (principal != null &&
        sameNormalizedAddressValue(address, activeAccount?.address) &&
        HistoryImports.limits.contains(limit) &&
        sentFolder == null &&
        confirmAlias == null &&
        !chooseSentFolder) {
      _initialInboxImports[principal] = _InitialInboxImport.attempted;
    }
    return _runMailboxImport(
      address,
      limit,
      sentFolder: sentFolder,
      confirmAlias: confirmAlias,
      chooseSentFolder: chooseSentFolder,
    );
  }

  Future<String?> historySentFolder(String address) async {
    final binding = await _accountBindingForAddress(address);
    final db = await _databaseBuilder();
    final manual = await db.readMailboxHistory(binding.deltaAccountId, address);
    if (manual != null) return manual.folder;
    final poll = await db.readMailboxHistory(
      binding.deltaAccountId,
      address,
      background: true,
    );
    return poll?.folder;
  }

  StreamSubscription<ExternalEmailAccountsSnapshot>?
  _mailboxAccountsSubscription;
  Timer? _sentPollTimer;

  void _cancelSentPoll() {
    _sentPollTimer?.cancel();
    _sentPollTimer = null;
  }

  bool get _mailAppVisible {
    if (!AndroidMessagingRuntime.instance.activityAttached.value) return false;
    final lifecycle = SchedulerBinding.instance.lifecycleState;
    return lifecycle == AppLifecycleState.resumed ||
        lifecycle == AppLifecycleState.inactive;
  }

  bool _canCheckMailbox(int id) =>
      _acceptsRuntimeWork &&
      hasActiveSession &&
      !_nativeCleanupPending &&
      (_mailAppVisible || _canPollMailbox(id));

  Future<bool> _shouldStartInitialInbox(int id, String address) async {
    final previous = _initialInboxImports[id];
    if (previous != null) {
      return previous == _InitialInboxImport.waitingForForeground;
    }
    final db = await _databaseBuilder();
    final saved = await db.readMailboxHistory(id, address);
    if (saved != null &&
        (saved.phase != MailboxHistoryPhase.idle ||
            saved.inboxCursor != null)) {
      return false;
    }
    final legacy = await _transport.getCoreConfig(
      'ui.axichat.inbox_history_cursor',
      accountId: id,
    );
    return legacy == null || legacy.isEmpty;
  }

  void _scheduleSentPoll(Duration delay) {
    _cancelSentPoll();
    if (!_acceptsRuntimeWork ||
        !hasActiveSession ||
        (!_hasLinkedMailboxes && !_mailAppVisible)) {
      return;
    }
    late final Timer timer;
    timer = Timer(delay, () async {
      bool current() =>
          identical(timer, _sentPollTimer) &&
          _acceptsRuntimeWork &&
          hasActiveSession &&
          !_nativeCleanupPending;
      try {
        if (!current() || (!_mailAppVisible && !_hasLinkedMailboxes)) return;
        final ids = _usableDeltaAccountIds(await _transport.accountIds());
        if (!current() || !ids.contains(principalDeltaAccountId)) return;
        await Future.wait([
          for (final id in ids)
            if (_canCheckMailbox(id))
              _runLinkedAccountFailureIsolated(
                accountId: id,
                operation: 'check new sent mail',
                body: () async {
                  if (!await _transport.isConfigured(accountId: id)) return;
                  final address = await _validatedDeltaAccountAddress(id);
                  if (!current() || !_canCheckMailbox(id)) return;
                  try {
                    final initialInbox =
                        id == principalDeltaAccountId &&
                        await _shouldStartInitialInbox(id, address) &&
                        _initialInboxImports[id] !=
                            _InitialInboxImport.attempted;
                    if (!current() || !_canCheckMailbox(id)) return;
                    if (initialInbox) {
                      _initialInboxImports[id] = _InitialInboxImport.attempted;
                    }
                    await _runMailboxImport(
                      address,
                      HistoryImports.defaultLimit,
                      live: !initialInbox,
                      pollAccountId: id,
                    );
                  } on HistoryImportUnavailable {
                    _log.fine('Sent folder check interrupted');
                  }
                },
              ),
        ]);
      } on DeltaSafeException catch (error) {
        _log.fine('Checking Sent mail', error);
      } on EmailDeltaWorkerRuntimeException catch (error) {
        _log.fine('Checking Sent mail', error);
      } on EmailProvisioningException catch (error) {
        _log.fine('Checking Sent mail', error);
      } finally {
        if (current()) _scheduleSentPoll(_imapSentPollIntervalSingleConnection);
      }
    });
    _sentPollTimer = timer;
  }

  void _scheduleExistingHistoryImportForAccount(
    int accountId, {
    required int generation,
  }) {
    if (generation != _credentialSession.generation ||
        !_acceptsRuntimeWork ||
        !hasActiveSession ||
        (accountId == principalDeltaAccountId && !_mailAppVisible)) {
      return;
    }
    _pendingExistingHistoryImportAccountIds.add(accountId);
    if (_pendingExistingHistoryImportTask != null) {
      return;
    }
    final sessionOperationId = _existingHistoryImportSessionOperationId;
    final task = Future<void>(
      () => _drainPendingExistingHistoryImports(sessionOperationId),
    );
    _pendingExistingHistoryImportTask = task;
    fireAndForget(() async {
      try {
        await task;
      } finally {
        if (identical(_pendingExistingHistoryImportTask, task)) {
          _pendingExistingHistoryImportTask = null;
        }
        if (sessionOperationId == _existingHistoryImportSessionOperationId &&
            _pendingExistingHistoryImportAccountIds.isNotEmpty) {
          final nextAccountId = _pendingExistingHistoryImportAccountIds.first;
          _scheduleExistingHistoryImportForAccount(
            nextAccountId,
            generation: generation,
          );
        }
      }
    }, operationName: 'EmailService.runPendingExistingHistoryImports');
  }

  Future<void> _drainPendingExistingHistoryImports(
    int sessionOperationId,
  ) async {
    while (sessionOperationId == _existingHistoryImportSessionOperationId &&
        _pendingExistingHistoryImportAccountIds.isNotEmpty) {
      final accountId = _pendingExistingHistoryImportAccountIds.first;
      _pendingExistingHistoryImportAccountIds.remove(accountId);
      if (_initialInboxImports.containsKey(accountId)) continue;
      try {
        final address = await _validatedDeltaAccountAddress(accountId);
        final scope = _requireActiveScope();
        if (!_isExistingHistoryImportSessionCurrent(
          scope: scope,
          sessionOperationId: sessionOperationId,
        )) {
          return;
        }
        if (!_acceptsRuntimeWork ||
            (accountId == principalDeltaAccountId && !_mailAppVisible) ||
            _initialInboxImports.containsKey(accountId)) {
          continue;
        }
        _initialInboxImports[accountId] = _InitialInboxImport.attempted;
        await _runMailboxImport(
          address,
          HistoryImports.defaultLimit,
          pollAccountId: accountId,
        );
      } on HistoryImportUnavailable {
        _log.warning('Initial Inbox history check did not finish.');
      } on EmailProvisioningException {
        _log.warning('Inbox history account unavailable.');
      }
    }
  }

  int _existingHistoryImportAccountOperationId(int accountId) {
    final operationId = _existingHistoryImportAccountOperationIds[accountId];
    if (operationId != null) {
      return operationId;
    }
    _existingHistoryImportAccountOperationIds[accountId] = 0;
    return 0;
  }

  bool _isExistingHistoryImportSessionCurrent({
    required String scope,
    required int sessionOperationId,
  }) {
    return sessionOperationId == _existingHistoryImportSessionOperationId &&
        _activeCredentialScope == scope;
  }

  bool _isExistingHistoryImportAccountCurrent({
    required String scope,
    required int sessionOperationId,
    required int accountId,
    required int accountOperationId,
  }) {
    return _isExistingHistoryImportSessionCurrent(
          scope: scope,
          sessionOperationId: sessionOperationId,
        ) &&
        _existingHistoryImportAccountOperationIds[accountId] ==
            accountOperationId;
  }

  void _cancelExistingHistoryImportForAccount({
    required int accountId,
    required String address,
  }) {
    final operationId = _existingHistoryImportAccountOperationId(accountId);
    historyImports.forget(HistorySource(MessageTransport.email, address));
    _initialInboxImports.remove(accountId);
    _existingHistoryImportAccountOperationIds[accountId] = operationId + 1;
    _pendingExistingHistoryImportAccountIds.remove(accountId);
  }

  void _cancelExistingHistoryImports() {
    unawaited(_mailboxAccountsSubscription?.cancel());
    _mailboxAccountsSubscription = null;
    _cancelSentPoll();
    historyImports.clear();
    _initialInboxImports.clear();
    _existingHistoryImportSessionOperationId += 1;
    _pendingExistingHistoryImportAccountIds.clear();

    _pendingExistingHistoryImportTask = null;
  }

  Future<void> dismissExistingEmailHistoryImportPrompt() async {
    final scope = _activeCredentialScope;
    if (scope != null) {
      _emailHistoryImportPromptSnoozedScopes.add(scope);
    }
    _setEmailHistoryImportPromptStatus(
      EmailHistoryImportPromptStatus.hidden,
      source: _EmailSyncSource.unknown,
    );
  }

  Future<void> _completeExistingHistoryImport({
    required String scope,
    required Iterable<int> accountIds,
    required _EmailSyncSource source,
    required bool updatePrompt,
  }) async {
    for (final accountId in accountIds) {
      await _deleteExistingHistoryImportJournal(
        scope: scope,
        accountId: accountId,
      );
    }
    if (updatePrompt) {
      await _recordEmailHistoryImportPromptState(
        _emailHistoryImportPromptStatusAttemptFinished,
      );
      _setEmailHistoryImportPromptStatus(
        EmailHistoryImportPromptStatus.completed,
        source: source,
      );
    }
  }

  Future<void> _disableExistingHistoryImport(int accountId) =>
      _setRequiredDeltaCoreConfig(
        key: _fetchExistingMsgsConfigKey,
        value: _fetchExistingMsgsDisabledValue,
        accountId: accountId,
      );

  Future<EmailHistoryImportJournal?> _ensureExistingHistoryImportJournal({
    required String scope,
    required int accountId,
    required bool resetProjection,
    bool Function()? isStillRelevant,
  }) async {
    final existing = await _readExistingHistoryImportJournal(
      scope: scope,
      accountId: accountId,
    );
    if (isStillRelevant?.call() == false) {
      return null;
    }
    if (existing != null) {
      if (resetProjection ||
          _shouldResetExistingHistoryImportJournalProjection(existing)) {
        return _saveExistingHistoryImportJournal(
          scope: scope,
          accountId: accountId,
          status: _existingHistoryImportJournalStatusImporting,
          watermarkDeltaMsgId: existing.watermarkDeltaMsgId,
          targetDeltaMsgId: existing.targetDeltaMsgId,
          lastProjectedDeltaMsgId:
              _existingHistoryImportProjectionStartDeltaMsgId,
          fetchCompleted: resetProjection ? false : existing.fetchCompleted,
          isStillRelevant: isStillRelevant,
        );
      }
      return existing;
    }
    final watermarkDeltaMsgId = await _transport.maxMessageId(
      accountId: accountId,
    );
    return _saveExistingHistoryImportJournal(
      scope: scope,
      accountId: accountId,
      status: _existingHistoryImportJournalStatusImporting,
      watermarkDeltaMsgId: watermarkDeltaMsgId,
      targetDeltaMsgId: watermarkDeltaMsgId,
      lastProjectedDeltaMsgId: _existingHistoryImportProjectionStartDeltaMsgId,
      fetchCompleted: false,
      isStillRelevant: isStillRelevant,
    );
  }

  bool _shouldResetExistingHistoryImportJournalProjection(
    EmailHistoryImportJournal journal,
  ) {
    return journal.watermarkDeltaMsgId >
            _existingHistoryImportProjectionStartDeltaMsgId &&
        journal.lastProjectedDeltaMsgId >= journal.watermarkDeltaMsgId;
  }

  Future<EmailHistoryImportJournal?> _readExistingHistoryImportJournal({
    required String scope,
    required int accountId,
  }) {
    return _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      final EmailHistoryImportJournalStore? journalStore =
          db is EmailHistoryImportJournalStore
          ? db as EmailHistoryImportJournalStore
          : null;
      if (journalStore == null) {
        return null;
      }
      return journalStore.getEmailHistoryImportJournal(
        accountJid: scope,
        deltaAccountId: accountId,
      );
    });
  }

  Future<EmailHistoryImportJournal> _saveExistingHistoryImportJournal({
    required String scope,
    required int accountId,
    required String status,
    required int watermarkDeltaMsgId,
    required int targetDeltaMsgId,
    required int lastProjectedDeltaMsgId,
    required bool fetchCompleted,
    bool Function()? isStillRelevant,
  }) async {
    await _trackAppDatabaseOperation(() async {
      if (isStillRelevant?.call() == false) {
        return;
      }
      final db = await _databaseBuilder();
      if (isStillRelevant?.call() == false) {
        return;
      }
      final EmailHistoryImportJournalStore? journalStore =
          db is EmailHistoryImportJournalStore
          ? db as EmailHistoryImportJournalStore
          : null;
      if (journalStore == null) {
        return;
      }
      await journalStore.saveEmailHistoryImportJournal(
        accountJid: scope,
        deltaAccountId: accountId,
        status: status,
        watermarkDeltaMsgId: watermarkDeltaMsgId,
        targetDeltaMsgId: targetDeltaMsgId,
        lastProjectedDeltaMsgId: lastProjectedDeltaMsgId,
        fetchCompleted: fetchCompleted,
      );
    });
    return EmailHistoryImportJournal(
      accountJid: scope,
      deltaAccountId: accountId,
      status: status,
      watermarkDeltaMsgId: watermarkDeltaMsgId,
      targetDeltaMsgId: targetDeltaMsgId,
      lastProjectedDeltaMsgId: lastProjectedDeltaMsgId,
      fetchCompleted: fetchCompleted,
      updatedAt: DateTime.timestamp(),
    );
  }

  Future<void> _deleteExistingHistoryImportJournal({
    required String scope,
    required int accountId,
  }) {
    return _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      final EmailHistoryImportJournalStore? journalStore =
          db is EmailHistoryImportJournalStore
          ? db as EmailHistoryImportJournalStore
          : null;
      if (journalStore == null) {
        return;
      }
      await journalStore.deleteEmailHistoryImportJournal(
        accountJid: scope,
        deltaAccountId: accountId,
      );
    });
  }

  Future<void> _yieldAfterExistingHistoryImportProjectionBatch() {
    return Future<void>.delayed(_existingHistoryImportProjectionYieldDelay);
  }

  Future<void> _recordEmailHistoryImportPromptState(String status) async {
    final scope = _activeCredentialScope;
    if (scope == null) {
      return;
    }
    await _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      final LocalPromptStateStore? promptStore = db is LocalPromptStateStore
          ? db as LocalPromptStateStore
          : null;
      if (promptStore == null) {
        return;
      }
      await promptStore.saveLocalPromptState(
        accountJid: scope,
        promptId: _emailHistoryImportPromptId,
        status: status,
      );
    });
  }

  Future<bool> _emailHistoryImportPromptAttemptFinished() async {
    final scope = _activeCredentialScope;
    if (scope == null) {
      return true;
    }
    return _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      final LocalPromptStateStore? promptStore = db is LocalPromptStateStore
          ? db as LocalPromptStateStore
          : null;
      if (promptStore == null) {
        return true;
      }
      final status = await promptStore.getLocalPromptState(
        accountJid: scope,
        promptId: _emailHistoryImportPromptId,
      );
      return status == _emailHistoryImportPromptStatusAttemptFinished ||
          status == _emailHistoryImportPromptStatusCompleted;
    });
  }

  bool _emailHistoryImportPromptSnoozed() {
    final scope = _activeCredentialScope;
    return scope != null &&
        _emailHistoryImportPromptSnoozedScopes.contains(scope);
  }

  Future<void> _refreshEmailHistoryImportPromptStatus() async {
    if (!_endpointConfig.smtpEnabled ||
        _activeCredentialScope == null ||
        !hasActiveSession) {
      _setEmailHistoryImportPromptStatus(
        EmailHistoryImportPromptStatus.hidden,
        source: _EmailSyncSource.unknown,
      );
      return;
    }
    if (_syncState.historyImportPromptStatus.isImporting ||
        _syncState.historyImportPromptStatus.isCompleted ||
        _syncState.historyImportPromptStatus.isFailed) {
      return;
    }
    if (_emailHistoryImportPromptSnoozed() ||
        await _emailHistoryImportPromptAttemptFinished()) {
      _setEmailHistoryImportPromptStatus(
        EmailHistoryImportPromptStatus.hidden,
        source: _EmailSyncSource.unknown,
      );
      return;
    }
    _setEmailHistoryImportPromptStatus(
      EmailHistoryImportPromptStatus.visible,
      source: _EmailSyncSource.unknown,
    );
  }

  void _activateCredentialAccount({
    required String scope,
    required EmailAccount account,
  }) {
    _emailHistoryImportPromptSnoozedScopes.remove(scope);
    _credentialSession.activateAccount(scope: scope, account: account);
  }

  bool get _hasLinkedMailboxes => _externalAccounts.accounts.any(
    (account) =>
        account.status != ExternalEmailAccountStatus.authenticationRequired,
  );

  bool _canPollMailbox(int accountId) {
    final principal = principalDeltaAccountId;
    if (principal == null || principal == accountId) return false;
    final address = _transport.selfJidForAccount(accountId);
    if (address == null ||
        sameNormalizedAddressValue(address, activeAccount?.address)) {
      return false;
    }
    final account = _externalAccounts.accountFor(address);
    return account != null &&
        account.status != ExternalEmailAccountStatus.authenticationRequired;
  }

  Future<void> _pollLinkedMailboxes({bool Function()? isStillRelevant}) async {
    final epoch = _deltaOperationQueueEpoch;
    bool current() =>
        epoch == _deltaOperationQueueEpoch &&
        _acceptsRuntimeWork &&
        hasActiveSession &&
        !_nativeCleanupPending &&
        !_blocksRuntimeReentry &&
        !_transport.isIoRunning &&
        _hasLinkedMailboxes &&
        isStillRelevant?.call() != false;
    if (!current() || !_backgroundFetchQueue.isIdle) return;
    await _backgroundFetchQueue.run(() async {
      if (!current() || !await _ensureBackgroundSyncReady() || !current()) {
        return;
      }
      final ids = _usableDeltaAccountIds(await _transport.accountIds());
      if (!current() || !ids.contains(principalDeltaAccountId)) return;
      for (final id in ids) {
        if (!current()) return;
        if (!_canPollMailbox(id)) continue;
        await _runLinkedAccountFailureIsolated(
          accountId: id,
          operation: 'poll linked mailbox',
          body: () async {
            final fetched = await _transport.performBackgroundFetch(
              _imapSyncFetchTimeout,
              linkedAccountId: id,
            );
            if (!fetched || !current() || !_canPollMailbox(id)) return;
            await _syncFreshFromCore(
              accountId: id,
              isStillRelevant: current,
              reconcileProviderSpam: true,
            );
          },
        );
      }
    });
  }

  void _registerForegroundEmailFetchListener() {
    if (!Platform.isAndroid) {
      return;
    }
    _foregroundBridge?.registerListener(
      foregroundClientEmailDelta,
      _handleForegroundEmailTaskData,
    );
  }

  Future<void> _handleForegroundEmailTaskData(String data) async {
    if (data != ForegroundSocket.emailBackgroundFetchTickMessage) return;
    await _runMailboxPoll();
  }

  Future<void> _runMailboxPoll({bool Function()? isStillRelevant}) async {
    try {
      await _pollLinkedMailboxes(isStillRelevant: isStillRelevant);
    } on DeltaSafeException catch (error, stackTrace) {
      _log.fine('Mailbox poll failed.', error, stackTrace);
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      _log.fine('Mailbox worker poll failed.', error, stackTrace);
    } on TimeoutException catch (error, stackTrace) {
      _log.fine('Mailbox poll timed out.', error, stackTrace);
    } on EmailServiceStoppingException catch (error, stackTrace) {
      _log.fine('Mailbox poll stopped with the session.', error, stackTrace);
    }
  }

  Future<void> setForegroundKeepalive(bool enabled) async {
    if (!enabled) {
      await _stopForegroundKeepalive();
      if (hasActiveSession) {
        _startImapSyncLoop();
      }
      return;
    }
    if (!hasActiveSession) {
      return;
    }
    final bridge = _foregroundBridge;
    if (bridge == null) {
      _log.fine('Foreground bridge unavailable, skipping email foreground IO.');
      if (hasActiveSession) {
        _startImapSyncLoop();
      }
      return;
    }
    if (_foregroundKeepaliveEnabled) {
      if (await _foregroundKeepaliveRuntimeHealthy(bridge)) {
        await bridge.acquire(
          clientId: foregroundClientEmailDelta,
          config: buildForegroundServiceConfig(
            notificationText: 'Email sync active',
          ),
        );
        _foregroundKeepaliveLeaseAcquired = true;
        _log.fine('Email foreground IO already active.');
        return;
      }
      _log.warning(
        'Repairing stale email foreground IO. '
        'transport=${_transport.runtimeType}',
      );
      _foregroundKeepaliveEnabled = false;
    }

    final operationId = ++_foregroundKeepaliveOperationId;

    _log.info('Starting email foreground IO.');
    try {
      await bridge.acquire(
        clientId: foregroundClientEmailDelta,
        config: buildForegroundServiceConfig(
          notificationText: 'Email sync active',
        ),
      );
      _foregroundKeepaliveLeaseAcquired = true;
    } on Exception catch (error, stackTrace) {
      _foregroundKeepaliveEnabled = false;
      _foregroundKeepaliveLeaseAcquired = false;
      _log.warning(
        'Email foreground keepalive failed to acquire foreground service.',
        error,
        stackTrace,
      );
      if (hasActiveSession) {
        _startImapSyncLoop();
      }
      return;
    }
    if (!_isForegroundKeepaliveOpCurrent(operationId)) {
      await _releaseForegroundKeepaliveResources();
      return;
    }

    try {
      if (!_acceptsRuntimeWork) {
        await start();
      }
      if (!_isForegroundKeepaliveOpCurrent(operationId)) {
        await _releaseForegroundKeepaliveResources();
        if (hasActiveSession) {
          _startImapSyncLoop();
        }
        return;
      }
      _stopImapSyncLoop();
    } on Exception catch (error, stackTrace) {
      _foregroundKeepaliveEnabled = false;
      await _releaseForegroundKeepaliveResources();
      _log.warning(
        'Email foreground keepalive failed to keep worker runtime active.',
        error,
        stackTrace,
      );
      if (hasActiveSession) {
        _startImapSyncLoop();
      }
      return;
    }

    if (!_isForegroundKeepaliveOpCurrent(operationId)) {
      await _releaseForegroundKeepaliveResources();
      return;
    }

    _foregroundKeepaliveEnabled = true;
    _log.info('Email foreground IO started.');
  }

  @visibleForTesting
  EmailDeltaRuntime get debugTransportForTest => _transport;

  @visibleForTesting
  bool get debugImapSyncLoopActive => _imapSyncLoopToken != null;

  @visibleForTesting
  Future<void> debugRunImapSyncTick() async {
    final token = _imapSyncLoopToken;
    if (token == null) {
      return;
    }
    await _runImapSyncTick(token);
  }

  Stream<List<Message>> messageStreamForChat(
    String jid, {
    int start = 0,
    int end = _defaultPageSize,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async* {
    final db = await _databaseBuilder();
    final initial = await db.getChatMessages(
      jid,
      start: start,
      end: end,
      filter: filter,
    );
    yield initial;
    yield* db
        .watchChatMessages(jid, start: start, end: end, filter: filter)
        .skipWhile((messages) => listEquals(initial, messages))
        .distinct(listEquals);
  }

  Future<List<Message>> loadChatMessagesBefore({
    required String jid,
    required DateTime beforeTimestamp,
    required String beforeMessageId,
    int? beforeDeltaMsgId,
    required int limit,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    final db = await _databaseBuilder();
    return db.getChatMessagesBefore(
      jid,
      beforeTimestamp: beforeTimestamp,
      beforeMessageId: beforeMessageId,
      beforeDeltaMsgId: beforeDeltaMsgId,
      limit: limit,
      filter: filter,
    );
  }

  Future<({int accountId, Set<int> ids})?> openingUnreadEmailIds(
    Chat chat, {
    bool includeStoredUnread = false,
  }) async {
    final epoch = _deltaOperationQueueEpoch;
    bool isCurrent() =>
        epoch == _deltaOperationQueueEpoch &&
        _canProcessDeltaWork &&
        hasActiveSession;
    if (!isCurrent() || chat.type != ChatType.chat) return null;
    final peer = MessageTransport.email.addressKey(chat.peerJid);
    if (peer == null) return null;
    try {
      final account = await _accountBindingForChat(chat);
      if (!isCurrent()) return null;
      final storedBoundary = includeStoredUnread
          ? await _trackAppDatabaseOperation(() async {
              final db = await _databaseBuilder();
              if (!isCurrent()) return null;
              return db.getOldestUnreadEmailBackedMessageForChat(
                chat.chatId,
                filter: MessageTimelineFilter.allWithContact,
              );
            })
          : null;
      if (!isCurrent()) return null;
      final unread = await _transport.getUnreadMessageIdsByChat(
        accountId: account.deltaAccountId,
        senderAddress: peer,
      );
      final ids = unread.values.expand((messages) => messages).toSet();
      if (!isCurrent()) return null;
      if (ids.isNotEmpty) {
        await _trackAppDatabaseOperation(() async {
          final db = await _databaseBuilder();
          if (!isCurrent()) return;
          final missing = await db.getMissingDeltaMessageIds(
            ids,
            deltaAccountId: account.deltaAccountId,
          );
          if (missing.isNotEmpty && isCurrent()) {
            await _deltaConsumerForAccount(
              account.deltaAccountId,
            ).syncFreshMessages(missing, isCurrent: isCurrent);
          }
        });
      }
      if (!isCurrent()) return null;
      if (storedBoundary != null) {
        final id = storedBoundary.deltaMsgId;
        if (id == null ||
            storedBoundary.deltaAccountId != account.deltaAccountId) {
          return null;
        }
        ids.add(id);
      }
      return (accountId: account.deltaAccountId, ids: ids);
    } on EmailServiceStoppingException {
      return null;
    } on DeltaChatException {
      return null;
    } on TimeoutException {
      return null;
    } on EmailProvisioningException {
      return null;
    } on EmailDeltaWorkerRuntimeException {
      return null;
    } on DeltaSafeException {
      return null;
    }
  }

  Future<Message?> loadOldestUnreadEmailBackedMessageForChat(
    Chat chat, {
    int? unreadCount,
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    final resolution = await loadOldestUnreadEmailBackedBoundaryForChat(
      chat,
      unreadCount: unreadCount,
      filter: filter,
    );
    return resolution?.boundaryMessage;
  }

  Future<EmailUnreadBoundaryResolution?>
  loadOldestUnreadEmailBackedBoundaryForChat(
    Chat chat, {
    int? unreadCount,
    ({int accountId, Set<int> ids})? openingUnread,
    Set<String> displayedDuringOpening = const {},
    MessageTimelineFilter filter = MessageTimelineFilter.directOnly,
  }) async {
    if ((unreadCount ?? chat.unreadCount) <= _emptyUnreadCount) {
      return null;
    }
    final db = await _databaseBuilder();
    return db.getOldestUnreadEmailBackedBoundaryForChat(
      chat.chatId,
      openingUnread: openingUnread,
      displayedDuringOpening: displayedDuringOpening,
      filter: filter,
    );
  }

  Stream<List<Draft>> draftsStream({
    int start = 0,
    int end = _defaultPageSize,
  }) async* {
    await _ensureReady();
    final db = await _databaseBuilder();
    yield await db.getDrafts(start: start, end: end);
    yield* db.watchDrafts(start: start, end: end);
  }

  Stream<Chat?> chatStream(String jid) async* {
    await _ensureReady();
    final db = await _databaseBuilder();
    yield await db.getChat(jid);
    yield* db.watchChat(jid);
  }

  Future<void> _handleDeltaEvent(
    DeltaCoreEvent event, {
    required bool sourcePersistsAppStateInternally,
  }) async {
    final projected = await _persistDeltaEvent(
      event,
      sourcePersistsAppStateInternally: sourcePersistsAppStateInternally,
    );
    await _processDeltaEvent(projected);
  }

  Future<DeltaCoreEvent> _persistDeltaEvent(
    DeltaCoreEvent event, {
    required bool sourcePersistsAppStateInternally,
  }) async {
    if (sourcePersistsAppStateInternally) {
      return event;
    }
    final eventType = DeltaEventType.fromCode(event.type);
    if (eventType == null) {
      return event;
    }
    final accountId = event.accountId;
    if (accountId == null || accountId == DeltaAccountDefaults.legacyId) {
      _log.fine('Skipping Delta event persistence without account id.');
      return event;
    }
    final consumer = _deltaConsumerForAccount(accountId);
    return consumer.handle(event);
  }

  DeltaEventConsumer _deltaConsumerForAccount(int accountId) {
    return _deltaEventConsumers.putIfAbsent(
      accountId,
      () => DeltaEventConsumer(
        databaseBuilder: _databaseBuilder,
        core: _EmailRuntimeEventCore(
          transport: _transport,
          accountId: accountId,
        ),
        selfJidProvider: () => _selfSenderJidForAccount(accountId),
        xmppSelfJidProvider: _xmppSelfJidProvider,
        emailEncryptionBetaEnabledForAddress: (_, address) {
          final normalized = normalizedAddressValue(address);
          return normalized != null &&
              _emailEncryptionBetaEnabledByAddress[normalized] == true;
        },

        logger: _log,
        databaseOperationTracker: _trackAppDatabaseOperation,
      ),
    );
  }

  Future<bool> _bootstrapFromCoreOnMain({
    bool includeMessages = false,
    required bool projectUnread,
  }) async {
    final epoch = _deltaOperationQueueEpoch;
    bool isCurrent() =>
        epoch == _deltaOperationQueueEpoch && _acceptsRuntimeWork;
    final traceId = _nextTraceId('email.bootstrapFromCoreOnMain');
    final stopwatch = Stopwatch()..start();
    _traceEmailOperation(
      'email.bootstrapFromCoreOnMain',
      'start',
      id: traceId,
      fields: <String, Object?>{'includeMessages': includeMessages},
    );
    final accountIds = _usableDeltaAccountIds(await _transport.accountIds());
    _traceEmailOperation(
      'email.bootstrapFromCoreOnMain.accounts',
      'end',
      id: traceId,
      fields: <String, Object?>{
        'accountCount': accountIds.length,
        'elapsedMs': stopwatch.elapsedMilliseconds,
      },
    );
    var didBootstrap = false;
    for (final accountId in accountIds) {
      if (!isCurrent()) return false;
      await _runLinkedAccountFailureIsolated(
        accountId: accountId,
        operation: 'bootstrap email from core',
        body: () async {
          final accountWatch = Stopwatch()..start();
          await _transport.ensureAccountSession(accountId);
          final consumer = _deltaConsumerForAccount(accountId);
          if (!isCurrent()) return;
          if (await consumer.bootstrapFromCore(
            isCurrent: isCurrent,
            includeMessages: includeMessages,
            projectUnread: projectUnread,
          )) {
            didBootstrap = true;
          }
          _traceEmailOperation(
            'email.bootstrapFromCoreOnMain.account',
            'end',
            id: traceId,
            fields: <String, Object?>{
              'accountId': accountId,
              'elapsedMs': accountWatch.elapsedMilliseconds,
            },
          );
        },
      );
    }
    _traceEmailOperation(
      'email.bootstrapFromCoreOnMain',
      'end',
      id: traceId,
      fields: <String, Object?>{
        'didBootstrap': didBootstrap,
        'elapsedMs': stopwatch.elapsedMilliseconds,
      },
    );
    return didBootstrap;
  }

  Future<void> _refreshChatlistSnapshotOnMain({
    int? accountId,
    bool retryRecipientMetadata = false,
    bool allowExistingHistoryImportProjection = false,
  }) async {
    final epoch = _deltaOperationQueueEpoch;
    bool isCurrent() =>
        epoch == _deltaOperationQueueEpoch && _canProcessDeltaWork;
    final traceId = _nextTraceId('email.chatlistSnapshot');
    final stopwatch = Stopwatch()..start();
    _traceEmailOperation(
      'email.chatlistSnapshot',
      'start',
      id: traceId,
      fields: <String, Object?>{'accountId': accountId},
    );
    _lastChatlistRefreshCompletedAt = null;
    final accountIds = await _deltaAccountIdsForScope(accountId);
    _traceEmailOperation(
      'email.chatlistSnapshot.accounts',
      'end',
      id: traceId,
      fields: <String, Object?>{
        'accountCount': accountIds.length,
        'elapsedMs': stopwatch.elapsedMilliseconds,
      },
    );
    var allAccountsRefreshed = true;
    for (final resolvedAccountId in accountIds) {
      if (!isCurrent()) return;
      final refreshed = await _runLinkedAccountFailureIsolated(
        accountId: resolvedAccountId,
        operation: 'refresh email chat list',
        body: () async {
          final accountWatch = Stopwatch()..start();
          await _transport.ensureAccountSession(resolvedAccountId);
          await _repairStoredDeltaProjectionForCursor(
            scope: _activeCredentialScope,
            accountId: resolvedAccountId,
          );
          final consumer = _deltaConsumerForAccount(resolvedAccountId);
          await consumer.reconcileProviderSpamStates(isCurrent: isCurrent);
          if (!isCurrent()) return;
          await consumer.refreshChatlistSnapshot(isCurrent: isCurrent);
          if (!isCurrent()) return;
          fireAndForget(
            () => consumer.hydrateStoredRecipientMetadata(
              isCurrent: isCurrent,
              retryUnavailable: retryRecipientMetadata,
            ),
            operationName: 'EmailService.hydrateStoredRecipientMetadata',
          );
          _traceEmailOperation(
            'email.chatlistSnapshot.account',
            'end',
            id: traceId,
            fields: <String, Object?>{
              'accountId': resolvedAccountId,
              'elapsedMs': accountWatch.elapsedMilliseconds,
            },
          );
        },
      );
      if (!refreshed) {
        allAccountsRefreshed = false;
      }
    }
    _traceEmailOperation(
      'email.chatlistSnapshot',
      'end',
      id: traceId,
      fields: <String, Object?>{'elapsedMs': stopwatch.elapsedMilliseconds},
    );
    if (accountIds.isNotEmpty && allAccountsRefreshed && isCurrent()) {
      _recordChatlistRefreshCompleted(accountId: accountId);
    }
  }

  bool _shouldPrepareDeltaProjectionCursorBeforeFetch(
    _EmailCatchUpReason reason,
  ) {
    switch (reason) {
      case _EmailCatchUpReason.homeUnreadRefresh:
      case _EmailCatchUpReason.homeHistoryRefresh:
        return true;
      case _EmailCatchUpReason.mailPushHint:
      case _EmailCatchUpReason.syncInboxAndSent:
      case _EmailCatchUpReason.backgroundFetchDone:
      case _EmailCatchUpReason.incomingMsgBunch:
      case _EmailCatchUpReason.foregroundResume:
      case _EmailCatchUpReason.channelOverflow:
      case _EmailCatchUpReason.reconnectCatchUp:
        return false;
    }
  }

  bool _shouldProjectDeltaMessageCursorForCatchUp(_EmailCatchUpReason reason) {
    switch (reason) {
      case _EmailCatchUpReason.homeUnreadRefresh:
      case _EmailCatchUpReason.homeHistoryRefresh:
        return true;
      case _EmailCatchUpReason.mailPushHint:
      case _EmailCatchUpReason.syncInboxAndSent:
      case _EmailCatchUpReason.backgroundFetchDone:
      case _EmailCatchUpReason.incomingMsgBunch:
      case _EmailCatchUpReason.foregroundResume:
      case _EmailCatchUpReason.channelOverflow:
      case _EmailCatchUpReason.reconnectCatchUp:
        return false;
    }
  }

  Future<void> _ensureDeltaProjectionCursorsForCatchUp() async {
    final scope = _activeCredentialScope;
    if (scope == null) {
      return;
    }
    final accountIds = await _deltaAccountIdsForScope(null);
    for (final accountId in accountIds) {
      await _runLinkedAccountFailureIsolated(
        accountId: accountId,
        operation: 'prepare email projection cursor',
        body: () async {
          await _transport.ensureAccountSession(accountId);
          final cursor = await _readDeltaProjectionCursor(
            scope: scope,
            accountId: accountId,
          );
          if (cursor == null) {
            await _ensureDeltaProjectionCursor(
              scope: scope,
              accountId: accountId,
            );
            return;
          }
          await _repairStoredDeltaProjectionForCursor(
            scope: scope,
            accountId: accountId,
            cursor: cursor,
          );
        },
      );
    }
  }

  Future<int> _ensureDeltaProjectionCursor({
    required String scope,
    required int accountId,
  }) async {
    final cursor = await _readDeltaProjectionCursor(
      scope: scope,
      accountId: accountId,
    );
    if (cursor != null) {
      return cursor;
    }
    final maxMessageId = await _transport.maxMessageId(accountId: accountId);
    await _saveDeltaProjectionCursor(
      scope: scope,
      accountId: accountId,
      deltaMsgId: maxMessageId,
    );
    return maxMessageId;
  }

  Future<int?> _readDeltaProjectionCursor({
    required String scope,
    required int accountId,
  }) {
    return _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      final LocalPromptStateStore? promptStore = db is LocalPromptStateStore
          ? db as LocalPromptStateStore
          : null;
      if (promptStore == null) {
        return null;
      }
      final stored = await promptStore.getLocalPromptState(
        accountJid: scope,
        promptId: _deltaProjectionCursorPromptId(accountId),
      );
      final parsed = int.tryParse(stored ?? '');
      return parsed == null || parsed < 0 ? null : parsed;
    });
  }

  Future<void> _saveDeltaProjectionCursor({
    required String scope,
    required int accountId,
    required int deltaMsgId,
  }) {
    return _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      final LocalPromptStateStore? promptStore = db is LocalPromptStateStore
          ? db as LocalPromptStateStore
          : null;
      if (promptStore == null) {
        return;
      }
      await promptStore.saveLocalPromptState(
        accountJid: scope,
        promptId: _deltaProjectionCursorPromptId(accountId),
        status: deltaMsgId.toString(),
      );
    });
  }

  Future<void> _repairStoredDeltaProjectionForCursor({
    required String? scope,
    required int accountId,
    int? cursor,
  }) async {
    final resolvedScope = scope?.trim();
    if (resolvedScope == null || resolvedScope.isEmpty) {
      return;
    }
    final targetDeltaMsgId =
        cursor ??
        await _readDeltaProjectionCursor(
          scope: resolvedScope,
          accountId: accountId,
        );
    if (targetDeltaMsgId == null ||
        targetDeltaMsgId <= _existingHistoryImportProjectionStartDeltaMsgId) {
      return;
    }
    final repairKey = '$resolvedScope:$accountId:$targetDeltaMsgId';
    if (!_deltaProjectionCursorRepairCompletedKeys.add(repairKey)) {
      return;
    }
    final stopwatch = Stopwatch()..start();
    var repairedCount = 0;
    _traceEmailOperation(
      'email.deltaProjectionRepair',
      'start',
      fields: <String, Object?>{
        'accountId': accountId,
        'targetDeltaMsgId': targetDeltaMsgId,
      },
    );
    var completed = false;
    try {
      repairedCount = await _repairMissingStoredDeltaProjectionRange(
        accountId: accountId,
        targetDeltaMsgId: targetDeltaMsgId,
      );
      completed = true;
    } finally {
      if (!completed) {
        _deltaProjectionCursorRepairCompletedKeys.remove(repairKey);
      }
      _traceEmailOperation(
        'email.deltaProjectionRepair',
        'end',
        fields: <String, Object?>{
          'accountId': accountId,
          'targetDeltaMsgId': targetDeltaMsgId,
          'repairedCount': repairedCount,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
    }
  }

  Future<int> _repairMissingStoredDeltaProjectionRange({
    required int accountId,
    required int targetDeltaMsgId,
  }) async {
    var cursor = _existingHistoryImportProjectionStartDeltaMsgId;
    var repairedCount = 0;
    while (cursor < targetDeltaMsgId) {
      final page = await _transport.messageIdsAfter(
        afterId: cursor,
        limit: _existingHistoryImportDeltaIdPageSize,
        accountId: accountId,
      );
      if (page.isEmpty) {
        return repairedCount;
      }
      final boundedPage = page
          .where((id) => id <= targetDeltaMsgId)
          .toList(growable: false);
      if (boundedPage.isEmpty) {
        return repairedCount;
      }
      final missingIds = await _missingStoredDeltaMessageIds(
        boundedPage,
        accountId: accountId,
      );
      if (missingIds.isNotEmpty) {
        await _hydrateMessagesOnMain(
          missingIds,
          accountId: accountId,
          allowExistingHistoryImportProjection: true,
        );
        repairedCount += missingIds.length;
        await _yieldAfterExistingHistoryImportProjectionBatch();
      }
      cursor = boundedPage.last;
      if (page.length < _existingHistoryImportDeltaIdPageSize ||
          boundedPage.length < page.length) {
        return repairedCount;
      }
    }
    return repairedCount;
  }

  Future<List<int>> _missingStoredDeltaMessageIds(
    List<int> deltaMsgIds, {
    required int accountId,
  }) async {
    if (deltaMsgIds.isEmpty) {
      return const <int>[];
    }
    final db = await _databaseBuilder();
    final stored = await db.getMessagesByDeltaIds(
      deltaMsgIds,
      deltaAccountId: accountId,
    );
    final storedIds = <int>{};
    for (final message in stored) {
      final deltaMsgId = message.deltaMsgId;
      if (deltaMsgId != null) {
        storedIds.add(deltaMsgId);
      }
    }
    return deltaMsgIds
        .where((deltaMsgId) => !storedIds.contains(deltaMsgId))
        .toList(growable: false);
  }

  Future<_EmailFreshProjectionResult> _syncIncrementalFromCore({
    bool includeNoticedUnread = false,
    int? accountId,
    bool Function()? isStillRelevant,
    bool allowExistingHistoryImportProjection = false,
    bool reconcileProviderSpam = false,
  }) async {
    final projectedMessageCount = await _projectNewDeltaMessagesFromCore(
      accountId: accountId,
      isStillRelevant: isStillRelevant,
      allowExistingHistoryImportProjection:
          allowExistingHistoryImportProjection,
    );
    final freshProjection = await _syncFreshFromCore(
      accountId: accountId,
      includeNoticedUnread: includeNoticedUnread,
      isStillRelevant: isStillRelevant,
      reconcileProviderSpam: reconcileProviderSpam,
      allowExistingHistoryImportProjection:
          allowExistingHistoryImportProjection,
    );
    return _EmailFreshProjectionResult(
      freshIdCount: freshProjection.freshIdCount,
      syncedMessageCount:
          freshProjection.syncedMessageCount + projectedMessageCount,
      affectedChatCount: freshProjection.affectedChatCount,
    );
  }

  Future<int> _projectNewDeltaMessagesFromCore({
    int? accountId,
    bool Function()? isStillRelevant,
    bool allowExistingHistoryImportProjection = false,
  }) async {
    bool cancelled() => isStillRelevant?.call() == false;
    if (!await _ensureBackgroundSyncReady()) {
      return 0;
    }
    final scope = _activeCredentialScope;
    if (scope == null) {
      return 0;
    }
    var projectedCount = 0;
    final accountIds = await _deltaAccountIdsForScope(accountId);
    for (final accountId in accountIds) {
      if (cancelled()) {
        break;
      }
      var accountProjectedCount = 0;
      await _runLinkedAccountFailureIsolated(
        accountId: accountId,
        operation: 'project new email messages',
        body: () async {
          accountProjectedCount = await _projectNewDeltaMessagesForAccount(
            scope: scope,
            accountId: accountId,
            isCancelled: cancelled,
            allowExistingHistoryImportProjection:
                allowExistingHistoryImportProjection,
          );
        },
      );
      projectedCount += accountProjectedCount;
    }
    return projectedCount;
  }

  Future<int> _projectNewDeltaMessagesForAccount({
    required String scope,
    required int accountId,
    required bool Function() isCancelled,
    required bool allowExistingHistoryImportProjection,
  }) async {
    await _transport.ensureAccountSession(accountId);
    final existingCursor = await _readDeltaProjectionCursor(
      scope: scope,
      accountId: accountId,
    );
    if (existingCursor == null) {
      await _ensureDeltaProjectionCursor(scope: scope, accountId: accountId);
      return 0;
    }
    var cursor = existingCursor;
    var projectedCount = 0;
    final targetDeltaMsgId = await _transport.maxMessageId(
      accountId: accountId,
    );
    while (cursor < targetDeltaMsgId && !isCancelled()) {
      final page = await _transport.messageIdsAfter(
        afterId: cursor,
        limit: _existingHistoryImportDeltaIdPageSize,
        accountId: accountId,
      );
      if (page.isEmpty) {
        await _saveDeltaProjectionCursor(
          scope: scope,
          accountId: accountId,
          deltaMsgId: targetDeltaMsgId,
        );
        break;
      }
      final boundedPage = page
          .where((id) => id <= targetDeltaMsgId)
          .toList(growable: false);
      if (boundedPage.isEmpty) {
        await _saveDeltaProjectionCursor(
          scope: scope,
          accountId: accountId,
          deltaMsgId: targetDeltaMsgId,
        );
        break;
      }
      for (
        var index = 0;
        index < boundedPage.length && !isCancelled();
        index += _existingHistoryImportProjectionBatchSize
      ) {
        final end =
            index + _existingHistoryImportProjectionBatchSize >
                boundedPage.length
            ? boundedPage.length
            : index + _existingHistoryImportProjectionBatchSize;
        final batch = boundedPage.sublist(index, end);
        await _hydrateMessagesOnMain(
          batch,
          accountId: accountId,
          allowExistingHistoryImportProjection:
              allowExistingHistoryImportProjection,
        );
        cursor = batch.last;
        projectedCount += batch.length;
        await _saveDeltaProjectionCursor(
          scope: scope,
          accountId: accountId,
          deltaMsgId: cursor,
        );
        await _yieldAfterExistingHistoryImportProjectionBatch();
      }
      if (page.length < _existingHistoryImportDeltaIdPageSize ||
          boundedPage.length < page.length) {
        break;
      }
    }
    return projectedCount;
  }

  Future<_EmailFreshProjectionResult> _syncFreshFromCore({
    bool includeNoticedUnread = false,
    int? accountId,
    bool Function()? isStillRelevant,
    bool allowExistingHistoryImportProjection = false,
    bool reconcileProviderSpam = false,
  }) async {
    bool cancelled() => isStillRelevant?.call() == false;
    final traceId = _nextTraceId('email.freshProjection');
    final stopwatch = Stopwatch()..start();
    _traceEmailOperation(
      'email.freshProjection',
      'start',
      id: traceId,
      fields: <String, Object?>{
        'runtime': _runtimePhase.name,
        'hasSession': hasActiveSession,
      },
    );
    if (!await _ensureBackgroundSyncReady()) {
      _traceEmailOperation(
        'email.freshProjection',
        'skip',
        id: traceId,
        fields: <String, Object?>{
          'reason': 'backgroundSyncNotReady',
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return const _EmailFreshProjectionResult();
    }

    var syncedCount = 0;
    var freshIdCount = 0;
    var affectedChatCount = 0;
    final accountIds = await _deltaAccountIdsForScope(accountId);
    for (final accountId in accountIds) {
      if (cancelled()) {
        break;
      }
      var accountResult = const _EmailFreshProjectionResult();
      await _runLinkedAccountFailureIsolated(
        accountId: accountId,
        operation: 'synchronize fresh email messages',
        body: () async {
          accountResult = await _syncFreshFromCoreForAccount(
            includeNoticedUnread: includeNoticedUnread,
            accountId: accountId,
            isStillRelevant: isStillRelevant,
            traceId: traceId,
            reconcileProviderSpam: reconcileProviderSpam,
          );
        },
      );
      freshIdCount += accountResult.freshIdCount;
      syncedCount += accountResult.syncedMessageCount;
      affectedChatCount += accountResult.affectedChatCount;
    }
    _traceEmailOperation(
      'email.freshProjection',
      'end',
      id: traceId,
      fields: <String, Object?>{
        'accountCount': accountIds.length,
        'freshIdCount': freshIdCount,
        'syncedMessageCount': syncedCount,
        'affectedChatCount': affectedChatCount,
        'cancelled': cancelled(),
        'elapsedMs': stopwatch.elapsedMilliseconds,
      },
    );
    return _EmailFreshProjectionResult(
      freshIdCount: freshIdCount,
      syncedMessageCount: syncedCount,
      affectedChatCount: affectedChatCount,
    );
  }

  Future<_EmailFreshProjectionResult> _syncFreshFromCoreForAccount({
    required bool includeNoticedUnread,
    required int accountId,
    required bool Function()? isStillRelevant,
    required String traceId,
    required bool reconcileProviderSpam,
  }) async {
    final epoch = _deltaOperationQueueEpoch;
    bool isCurrent() =>
        epoch == _deltaOperationQueueEpoch &&
        _canProcessDeltaWork &&
        isStillRelevant?.call() != false;
    final accountWatch = Stopwatch()..start();
    if (!isCurrent()) return const _EmailFreshProjectionResult();
    await _transport.ensureAccountSession(accountId);
    if (reconcileProviderSpam) {
      await _deltaConsumerForAccount(
        accountId,
      ).reconcileProviderSpamStates(isCurrent: isCurrent);
    }
    if (!isCurrent()) return const _EmailFreshProjectionResult();
    final freshIds = includeNoticedUnread
        ? (await _transport.getUnreadMessageIdsByChat(
            accountId: accountId,
          )).values.expand((ids) => ids).toList()
        : await _transport.getFreshMessageIds(accountId: accountId);
    var syncedMessageCount = 0;
    var affectedChatCount = 0;
    if (freshIds.isNotEmpty && isCurrent()) {
      final syncResult = await _deltaConsumerForAccount(
        accountId,
      ).syncFreshMessages(freshIds, isCurrent: isCurrent);
      syncedMessageCount = syncResult.hydratedCount;
      affectedChatCount = syncResult.affectedChatCount;
    }
    _traceEmailOperation(
      'email.freshProjection.account',
      'end',
      id: traceId,
      fields: <String, Object?>{
        'accountId': accountId,
        'freshIdCount': freshIds.length,
        'syncedMessageCount': syncedMessageCount,
        'affectedChatCount': affectedChatCount,
        'elapsedMs': accountWatch.elapsedMilliseconds,
      },
    );
    return _EmailFreshProjectionResult(
      freshIdCount: freshIds.length,
      syncedMessageCount: syncedMessageCount,
      affectedChatCount: affectedChatCount,
    );
  }

  Future<void> _refreshStartupChatlistSnapshot({required int accountId}) async {
    try {
      await refreshChatlistFromCore(
        source: 'startup',
        force: true,
        accountId: accountId,
      );
    } on Exception catch (error, stackTrace) {
      _log.fine('Email startup chatlist refresh failed.', error, stackTrace);
    }
  }

  Future<void> _hydrateMessagesOnMain(
    List<int> messageIds, {
    int? accountId,
    bool allowExistingHistoryImportProjection = false,
    bool Function()? isStillRelevant,
  }) async {
    if (isStillRelevant?.call() == false) {
      return;
    }
    if (messageIds.isEmpty) {
      return;
    }
    final resolvedAccountId = accountId;
    if (resolvedAccountId == null) {
      _log.fine('Skipping Delta message hydration without account id.');
      return;
    }
    await _transport.ensureAccountSession(resolvedAccountId);
    final consumer = _deltaConsumerForAccount(resolvedAccountId);
    const int batchSize = 8;
    final affectedChatJids = <String>{};
    for (var index = 0; index < messageIds.length; index += batchSize) {
      if (isStillRelevant?.call() == false) {
        return;
      }
      final chunk = messageIds.skip(index).take(batchSize).toList();
      final results = await Future.wait(
        chunk.map(
          (messageId) => consumer.hydrateMessage(
            messageId,
            deferRfc822BodyContent: allowExistingHistoryImportProjection,
          ),
        ),
      );
      if (isStillRelevant?.call() == false) {
        return;
      }
      for (final result in results) {
        if (result == null || !result.affectsUserChat) {
          continue;
        }
        final chatId = result.chatId?.trim();
        if (chatId != null && chatId.isNotEmpty) {
          affectedChatJids.add(chatId);
        }
      }
    }
    if (affectedChatJids.isEmpty) {
      return;
    }
    final db = await _databaseBuilder();
    for (final chatId in affectedChatJids) {
      if (isStillRelevant?.call() == false) {
        return;
      }
      await db.repairChatSummaryFromMessages(chatId);
    }
  }

  Future<List<int>> _deltaAccountIdsForScope(int? accountId) async {
    final accountIds = _usableDeltaAccountIds(await _transport.accountIds());
    if (accountId != null) {
      if (accountId == DeltaAccountDefaults.legacyId) {
        return const <int>[];
      }
      return accountIds.contains(accountId) ? <int>[accountId] : const <int>[];
    }
    return accountIds;
  }

  Future<void> _processDeltaEvent(DeltaCoreEvent event) async {
    final eventType = DeltaEventType.fromCode(event.type);
    if (eventType == null) {
      return;
    }
    final traceDeltaEvent = _shouldTraceDeltaEvent(eventType);
    final traceId = traceDeltaEvent ? _nextTraceId('email.deltaEvent') : null;
    final stopwatch = traceDeltaEvent ? (Stopwatch()..start()) : null;
    if (traceId != null) {
      _traceEmailOperation(
        'email.deltaEvent',
        'start',
        id: traceId,
        fields: <String, Object?>{
          'type': eventType.name,
          'accountId': event.accountId,
          'data1': event.data1,
          'data2': event.data2,
        },
      );
    }
    int? eventAccountId() {
      final accountId = event.accountId;
      if (accountId == null) {
        _log.fine('Skipping ${eventType.name} Delta event without account id.');
      }
      return accountId;
    }

    try {
      switch (eventType) {
        case DeltaEventType.authenticationCompleted:
          break;
        case DeltaEventType.warning:
          _log.fine(event.data2Text ?? event.data1Text ?? 'Delta warning.');
          break;
        case DeltaEventType.error:
          final accountId = eventAccountId();
          if (accountId != null) {
            await _handleCoreError(event.data2Text, deltaAccountId: accountId);
          }
          break;
        case DeltaEventType.errorSelfNotInGroup:
          _handleSelfNotInGroup(event.data2Text);
          break;
        case DeltaEventType.incomingMsg:
          if (event.data2 > _deltaEventMessageUnset) {
            final accountId = eventAccountId();
            if (accountId == null) {
              break;
            }
            _queueNotification(
              chatId: event.data1,
              msgId: event.data2,
              accountId: accountId,
            );
          }
          break;
        case DeltaEventType.incomingMsgBunch:
          await _requestEmailCatchUp(_EmailCatchUpReason.incomingMsgBunch);
          break;
        case DeltaEventType.incomingReaction:
          final accountId = eventAccountId();
          if (accountId == null) {
            break;
          }
          await _handleIncomingReaction(
            chatId: event.data1,
            msgId: event.data2,
            accountId: accountId,
            reaction: event.data2Text,
          );
          break;
        case DeltaEventType.incomingWebxdcNotify:
          final accountId = eventAccountId();
          if (accountId == null) {
            break;
          }
          await _handleIncomingWebxdcNotify(
            chatId: event.data1,
            msgId: event.data2,
            accountId: accountId,
            text: event.data2Text,
          );
          break;
        case DeltaEventType.msgRead:
          final accountId = eventAccountId();
          if (accountId == null) {
            break;
          }
          await _handleMessageRead(
            event.data1,
            event.data2,
            accountId: accountId,
          );
          break;
        case DeltaEventType.msgsNoticed:
          final accountId = eventAccountId();
          if (accountId == null) {
            break;
          }
          await _handleMessagesNoticed(event.data1, accountId: accountId);
          break;
        case DeltaEventType.chatModified:
          break;
        case DeltaEventType.chatDeleted:
          final accountId = eventAccountId();
          if (accountId == null) {
            break;
          }
          await _handleChatDeleted(event, accountId: accountId);
          break;
        case DeltaEventType.contactsChanged:
          _scheduleContactsSyncFromCore();
          break;
        case DeltaEventType.accountsBackgroundFetchDone:
          await _handleBackgroundFetchDone();
          break;
        case DeltaEventType.connectivityChanged:
          await _refreshConnectivityState(
            source: _EmailSyncSource.connectivityChangedEvent,
          );
          await _refreshExternalAccountsSnapshot();
          break;
        case DeltaEventType.channelOverflow:
          await _handleChannelOverflow();
          break;
        default:
          break;
      }
    } finally {
      if (traceId != null && stopwatch != null) {
        _traceEmailOperation(
          'email.deltaEvent',
          'end',
          id: traceId,
          fields: <String, Object?>{
            'type': eventType.name,
            'elapsedMs': stopwatch.elapsedMilliseconds,
          },
        );
      }
    }
  }

  bool _shouldTraceDeltaEvent(DeltaEventType eventType) {
    switch (eventType) {
      case DeltaEventType.incomingMsg:
      case DeltaEventType.incomingMsgBunch:
      case DeltaEventType.msgsChanged:
      case DeltaEventType.chatModified:
      case DeltaEventType.accountsBackgroundFetchDone:
      case DeltaEventType.channelOverflow:
      case DeltaEventType.error:
      case DeltaEventType.errorSelfNotInGroup:
        return true;
      default:
        return false;
    }
  }

  void _enqueueDeltaOperation(
    Future<void> Function() operation, {
    String? operationName,
  }) {
    if (!_canProcessDeltaWork) {
      return;
    }
    final int epoch = _deltaOperationQueueEpoch;
    _deltaOperationQueue = _runDeltaOperation(
      previous: _deltaOperationQueue,
      epoch: epoch,
      operation: operation,
      operationName: operationName,
    );
  }

  Future<void> _runDeltaOperation({
    required Future<void> previous,
    required int epoch,
    required Future<void> Function() operation,
    String? operationName,
  }) async {
    try {
      await previous;
      if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) {
        return;
      }
      await operation();
    } on Exception catch (error, stackTrace) {
      final operationLabel = operationName ?? 'delta operation';
      _log.warning(
        'Unhandled $operationLabel failure (${error.runtimeType}).',
        error.runtimeType,
        stackTrace,
      );
    }
  }

  Future<void> _resetDeltaOperationQueue() async {
    _deltaOperationQueueEpoch += 1;
    _backgroundFetchInFlight = null;
    _deltaOperationQueue = Future<void>.value();
    final subscription = _providerSpamMoveSubscription;
    _providerSpamMoveSubscription = null;
    _providerSpamMoveObserverStart = null;
    final ready = _providerSpamMoveObserverReady;
    _providerSpamMoveObserverReady = null;
    if (ready != null && !ready.isCompleted) ready.complete();
    _pendingProviderSpamMoves = {};
    _providerSpamMoveUpdates.clear();
    await subscription?.cancel();
  }

  void _queueNotification({
    required int chatId,
    required int msgId,
    required int accountId,
  }) {
    if (!_canProcessDeltaWork) {
      return;
    }
    _notificationQueue.enqueue(
      chatId: chatId,
      msgId: msgId,
      accountId: accountId,
      flushDelay: _notificationFlushDelay,
      onFlush: () {
        _enqueueDeltaOperation(
          _flushQueuedNotifications,
          operationName: _deltaQueueOperationNameFlushQueuedNotifications,
        );
      },
    );
  }

  void _scheduleContactsSyncFromCore() {
    if (!_canProcessDeltaWork) {
      return;
    }
    if (_contactsSyncTimer != null) {
      return;
    }
    _contactsSyncTimer = Timer(_contactsSyncDebounce, () {
      _contactsSyncTimer = null;
      _enqueueDeltaOperation(
        syncContactsFromCore,
        operationName: _deltaQueueOperationNameSyncContactsFromCore,
      );
    });
  }

  void _cancelContactsSyncTimer() {
    _contactsSyncTimer?.cancel();
    _contactsSyncTimer = null;
  }

  Future<void> _flushQueuedNotifications() async {
    if (!_canProcessDeltaWork) {
      _notificationQueue.clear();
      return;
    }
    final pending = _notificationQueue.drain();
    if (pending.isEmpty) return;
    final notifiedEmailRfcGroups = <String>{};
    for (final entry in pending) {
      await _notifyIncoming(
        chatId: entry.chatId,
        msgId: entry.msgId,
        accountId: entry.accountId,
        notifiedEmailRfcGroups: notifiedEmailRfcGroups,
      );
    }
  }

  Future<void> _handleMessagesNoticed(
    int chatId, {
    required int accountId,
  }) async {
    final epoch = _deltaOperationQueueEpoch;
    final messageIds = _notificationQueue.messageIdsForChat(
      chatId,
      accountId: accountId,
    );
    final db = await _databaseBuilder();
    final unread = await db.getUndisplayedMessagesByDeltaChat(
      deltaAccountId: accountId,
      deltaChatId: chatId,
    );
    final unreadById = {
      for (final row in unread)
        if (!row.displayed && row.deltaMsgId != null) row.deltaMsgId!: row,
    };
    final candidates = {...messageIds, ...unreadById.keys};
    if (candidates.isEmpty) return;
    final statuses = await _transport
        .getMessageStatuses(
          candidates.toList(growable: false),
          accountId: accountId,
        )
        .timeout(_foregroundFetchTimeout);
    if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) return;
    final seenChats = <String>{};
    final possiblyPosted = <String>{};
    final suppressed = <int>{};
    await db.transaction(() async {
      for (final status in statuses) {
        if (!candidates.contains(status.id) ||
            status.chatId != chatId ||
            status.isOutgoing ||
            (status.state != DeltaMessageState.inNoticed &&
                status.state != DeltaMessageState.inSeen)) {
          continue;
        }
        final row = unreadById[status.id];
        if (row != null && status.isIncomingSeen) {
          final current = await db.getMessageByDeltaId(
            status.id,
            deltaAccountId: accountId,
          );
          if (current != null &&
              current.deltaChatId == chatId &&
              current.chatId == row.chatId) {
            await db.markMessageDisplayed(
              current.stanzaID,
              chatId: current.chatId,
            );
            await db.markDeltaMessagesSeenSynced(
              deltaMsgIds: [status.id],
              deltaAccountId: accountId,
            );
            seenChats.add(current.chatId);
            if (!messageIds.contains(status.id)) {
              possiblyPosted.add(current.chatId);
            }
          }
        }
        suppressed.add(status.id);
      }
      for (final id in seenChats) {
        await db.repairUnreadCountForChat(id);
      }
    });
    if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) return;
    for (final id in suppressed) {
      _notificationQueue.dropMessage(
        chatId: chatId,
        msgId: id,
        accountId: accountId,
      );
    }
    for (final id in possiblyPosted) {
      if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) return;
      if (await db.countUnreadMessagesForChat(
            id,
            activeEmailSourcesOnly: true,
          ) ==
          0) {
        await _notificationService?.dismissMessageNotification(
          threadKey: _notificationThreadKey(id),
        );
      }
    }
  }

  Future<void> _handleMessageRead(
    int chatId,
    int messageId, {
    required int accountId,
  }) async {
    if (messageId <= _deltaEventMessageUnset) return;
    _notificationQueue.dropMessage(
      accountId: accountId,
      chatId: chatId,
      msgId: messageId,
    );
    final notificationService = _notificationService;
    if (notificationService == null) return;
    if (!_canProcessDeltaWork) return;
    final threadKey = await _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      final message = await db.getMessageByDeltaId(
        messageId,
        deltaAccountId: accountId,
      );
      if (message == null || message.deltaChatId != chatId) return null;
      if (await db.countUnreadMessagesForChat(
            message.chatId,
            activeEmailSourcesOnly: true,
          ) !=
          0) {
        return null;
      }
      return _notificationThreadKey(message.chatId);
    });
    if (threadKey == null || !_canProcessDeltaWork) {
      return;
    }
    await notificationService.dismissMessageNotification(threadKey: threadKey);
  }

  Future<void> _handleChatDeleted(
    DeltaCoreEvent event, {
    required int accountId,
  }) async {
    for (final id in _notificationQueue.messageIdsForChat(
      event.data1,
      accountId: accountId,
    )) {
      _notificationQueue.dropMessage(
        chatId: event.data1,
        msgId: id,
        accountId: accountId,
      );
    }
    final notifications = _notificationService;
    if (notifications == null ||
        event is! ProjectedEmailChatDeletion ||
        !_canProcessDeltaWork) {
      return;
    }
    final empty = await _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      return [
        for (final id in event.affectedChatIds)
          if (await db.countUnreadMessagesForChat(
                id,
                activeEmailSourcesOnly: true,
                excludeNativeChat: (accountId: accountId, chatId: event.data1),
              ) ==
              0)
            id,
      ];
    });
    for (final id in empty) {
      if (!_canProcessDeltaWork) return;
      await notifications.dismissMessageNotification(
        threadKey: _notificationThreadKey(id),
      );
    }
  }

  Future<_EmailNotificationTarget?> _notificationTargetForMessage({
    required XmppDatabase db,
    required _DeltaChatMessageId id,
  }) async {
    final message = await _lookupStoredDeltaMessage(db, id);
    if (message == null) {
      return null;
    }
    if (message.providerSpam ||
        message.warning == MessageWarning.emailSpamQuarantined) {
      return null;
    }
    final selfJid = _selfSenderJidForAccount(id.accountId);
    if (selfJid == null) {
      return null;
    }
    final senderAddress = normalizedAddressValue(message.senderJid);
    final selfAddress = normalizedAddressValue(selfJid);
    if (senderAddress == null || selfAddress == null) {
      return null;
    }
    if (senderAddress == selfAddress) {
      return null;
    }
    var chat = await db.getChat(message.chatId);
    if (chat == null) {
      return null;
    }
    final applyStoredChatSettings = _applyStoredChatSettings;
    if (applyStoredChatSettings != null) {
      chat = await applyStoredChatSettings(chat);
      if (chat == null) {
        return null;
      }
    }
    if (chat.spam) {
      return null;
    }
    final notificationBehavior = chat.effectiveNotificationBehavior;
    if (notificationBehavior?.isMuted ?? false) {
      return null;
    }
    final conversationTitle = _notificationConversationTitle(
      message: message,
      chat: chat,
    );
    return _EmailNotificationTarget(
      message: message,
      chat: chat,
      threadKey: _notificationThreadKey(chat.chatId),
      conversationTitle: conversationTitle,
      senderName: _notificationSenderName(
        message: message,
        chat: chat,
        conversationTitle: conversationTitle,
      ),
    );
  }

  Future<Message?> _lookupStoredDeltaMessage(
    XmppDatabase db,
    _DeltaChatMessageId id,
  ) async {
    final stored = await db.getMessageByDeltaId(
      id.msgId,
      deltaAccountId: id.accountId,
    );
    if (stored != null && _storedDeltaLocatorMatches(stored, id)) {
      return stored;
    }
    return null;
  }

  bool _storedDeltaLocatorMatches(Message message, _DeltaChatMessageId id) {
    return message.deltaMsgId == id.msgId &&
        message.deltaAccountId == id.accountId &&
        message.deltaChatId == id.chatId;
  }

  String _notificationThreadKey(String chatId) {
    final normalized = chatId.trim();
    if (normalized.isEmpty) {
      throw StateError('Notification chat ID is unavailable.');
    }
    final encoded = _notificationPayloadCodec.encodeChatId(normalized);
    if (encoded == null) {
      throw StateError('Notification chat ID cannot be encoded.');
    }
    return encoded;
  }

  String _notificationConversationTitle({
    required Message message,
    required Chat? chat,
  }) {
    final displayName = chat?.localizedDisplayName(_l10n).trim();
    if (displayName?.isNotEmpty == true) {
      return displayName!;
    }
    final sender = normalizeAddress(message.senderJid);
    if (sender != null && sender.isNotEmpty) {
      return _displayNameForAddress(sender);
    }
    return message.chatId.trim();
  }

  String _notificationSenderName({
    required Message message,
    required Chat? chat,
    required String conversationTitle,
  }) {
    final sender = normalizeAddress(message.senderJid);
    if (sender != null && sender.isNotEmpty) {
      final preferredDisplayName = chat?.type == ChatType.chat
          ? chat?.localizedDisplayName(_l10n)
          : null;
      return _displayNameForAddress(sender, displayName: preferredDisplayName);
    }
    return conversationTitle;
  }

  Future<_EmailNotificationTarget?> _notificationTargetForRfcGroup({
    required XmppDatabase db,
    required _EmailNotificationTarget target,
  }) async {
    final originId = target.message.originID?.trim();
    if (originId == null ||
        originId.isEmpty ||
        target.message.emailRfcGroupKey == null) {
      return target;
    }
    final siblings = await db.getEmailMessagesByRfcGroup(
      chatId: target.message.chatId,
      originID: originId,
    );
    final groupedSiblings = siblings
        .where(target.message.hasSameEmailRfcGroup)
        .toList(growable: false);
    if (groupedSiblings.length < 2) {
      return target;
    }
    final leader = groupedSiblings
        .where((message) => !message.displayed && message.hasUnreadContent)
        .firstOrNull;
    if (leader == null) {
      return null;
    }
    if (leader == target.message) {
      return target;
    }
    return _EmailNotificationTarget(
      message: leader,
      chat: target.chat,
      threadKey: target.threadKey,
      conversationTitle: target.conversationTitle,
      senderName: target.senderName,
    );
  }

  Future<void> _notifyIncoming({
    required int chatId,
    required int msgId,
    required int accountId,
    required Set<String> notifiedEmailRfcGroups,
  }) async {
    final notificationService = _notificationService;
    if (notificationService == null) return;
    if (!_canProcessDeltaWork) return;
    try {
      final delivery = await _trackAppDatabaseOperation(() async {
        final db = await _databaseBuilder();
        var target = await _notificationTargetForMessage(
          db: db,
          id: _DeltaChatMessageId(
            accountId: accountId,
            chatId: chatId,
            msgId: msgId,
          ),
        );
        if (target == null) {
          return null;
        }
        target = await _notificationTargetForRfcGroup(db: db, target: target);
        if (target == null) {
          return null;
        }
        if (target.message.displayed || !target.message.hasUnreadContent) {
          return null;
        }
        if (_emailRfcGroupWasNotified(
          message: target.message,
          notifiedEmailRfcGroups: notifiedEmailRfcGroups,
        )) {
          return null;
        }
        final notificationBody = await _notificationBody(
          db: db,
          message: target.message,
          l10n: _l10n,
        );
        if (notificationBody == null) {
          return null;
        }
        final threadKey = target.threadKey;
        if (threadKey.isEmpty) {
          return null;
        }
        return _EmailNotificationDelivery(
          target: target,
          body: notificationBody,
          threadKey: threadKey,
          showPreview: NotificationPreviewSetting.resolveOverride(
            target.previewSetting,
            notificationService.notificationPreviewsEnabled,
          ),
        );
      });
      if (delivery == null || !_canProcessDeltaWork) {
        return;
      }
      final target = delivery.target;
      if (!_canProcessDeltaWork) {
        return;
      }
      await notificationService.sendMessageNotification(
        title: target.localizedTitle(_l10n),
        body: delivery.body,
        senderName: target.senderName,
        senderKey: target.senderKey,
        conversationTitle: target.conversationTitle,
        sentAt: target.sentAt,
        isGroupConversation: target.isGroupConversation,
        ignoreChannelMute: target.ignoreChannelMute,
        payload: delivery.threadKey,
        threadKey: delivery.threadKey,
        showPreviewOverride: delivery.showPreview,
        channel: MessageNotificationChannel.email,
      );
      _markEmailRfcGroupNotified(
        message: target.message,
        notifiedEmailRfcGroups: notifiedEmailRfcGroups,
      );
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Failed to raise notification for email message '
        'dc-msg-$msgId accountId=$accountId',
        error,
        stackTrace,
      );
    }
  }

  bool _emailRfcGroupWasNotified({
    required Message message,
    required Set<String> notifiedEmailRfcGroups,
  }) {
    final rfcGroupKey = message.emailRfcGroupKey;
    return rfcGroupKey != null && notifiedEmailRfcGroups.contains(rfcGroupKey);
  }

  void _markEmailRfcGroupNotified({
    required Message message,
    required Set<String> notifiedEmailRfcGroups,
  }) {
    final rfcGroupKey = message.emailRfcGroupKey;
    if (rfcGroupKey != null) {
      notifiedEmailRfcGroups.add(rfcGroupKey);
    }
  }

  Future<void> _handleIncomingReaction({
    required int chatId,
    required int msgId,
    required int accountId,
    String? reaction,
  }) async {
    final notificationService = _notificationService;
    if (notificationService == null) return;
    if (!_canProcessDeltaWork) return;
    try {
      final delivery = await _trackAppDatabaseOperation(() async {
        final db = await _databaseBuilder();
        final target = await _notificationTargetForMessage(
          db: db,
          id: _DeltaChatMessageId(
            accountId: accountId,
            chatId: chatId,
            msgId: msgId,
          ),
        );
        if (target == null) {
          return null;
        }
        final normalizedReaction = reaction?.trim();
        final body = normalizedReaction == null || normalizedReaction.isEmpty
            ? _l10n.notificationReactionFallback
            : _l10n.notificationReactionLabel(normalizedReaction);
        final threadKey = target.threadKey;
        if (threadKey.isEmpty) {
          return null;
        }
        return _EmailNotificationDelivery(
          target: target,
          body: body,
          threadKey: threadKey,
          showPreview: NotificationPreviewSetting.resolveOverride(
            target.previewSetting,
            notificationService.notificationPreviewsEnabled,
          ),
        );
      });
      if (delivery == null || !_canProcessDeltaWork) {
        return;
      }
      final target = delivery.target;
      await notificationService.sendMessageNotification(
        title: target.localizedTitle(_l10n),
        body: delivery.body,
        senderName: target.senderName,
        senderKey: target.senderKey,
        conversationTitle: target.conversationTitle,
        sentAt: target.sentAt,
        isGroupConversation: target.isGroupConversation,
        ignoreChannelMute: target.ignoreChannelMute,
        payload: delivery.threadKey,
        threadKey: delivery.threadKey,
        showPreviewOverride: delivery.showPreview,
        channel: MessageNotificationChannel.email,
      );
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Failed to raise reaction notification for email message '
        'dc-msg-$msgId accountId=$accountId',
        error,
        stackTrace,
      );
    }
  }

  Future<void> _handleIncomingWebxdcNotify({
    required int chatId,
    required int msgId,
    required int accountId,
    String? text,
  }) async {
    final notificationService = _notificationService;
    if (notificationService == null) return;
    if (!_canProcessDeltaWork) return;
    try {
      final delivery = await _trackAppDatabaseOperation(() async {
        final db = await _databaseBuilder();
        final target = await _notificationTargetForMessage(
          db: db,
          id: _DeltaChatMessageId(
            accountId: accountId,
            chatId: chatId,
            msgId: msgId,
          ),
        );
        if (target == null) {
          return null;
        }
        final normalizedText = text?.trim();
        final body = normalizedText == null || normalizedText.isEmpty
            ? _l10n.notificationWebxdcFallback
            : normalizedText;
        final threadKey = target.threadKey;
        if (threadKey.isEmpty) {
          return null;
        }
        return _EmailNotificationDelivery(
          target: target,
          body: body,
          threadKey: threadKey,
          showPreview: NotificationPreviewSetting.resolveOverride(
            target.previewSetting,
            notificationService.notificationPreviewsEnabled,
          ),
        );
      });
      if (delivery == null || !_canProcessDeltaWork) {
        return;
      }
      final target = delivery.target;
      await notificationService.sendMessageNotification(
        title: target.localizedTitle(_l10n),
        body: delivery.body,
        senderName: target.senderName,
        senderKey: target.senderKey,
        conversationTitle: target.conversationTitle,
        sentAt: target.sentAt,
        isGroupConversation: target.isGroupConversation,
        ignoreChannelMute: target.ignoreChannelMute,
        payload: delivery.threadKey,
        threadKey: delivery.threadKey,
        showPreviewOverride: delivery.showPreview,
        channel: MessageNotificationChannel.email,
      );
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Failed to raise webxdc notification for email message '
        'dc-msg-$msgId accountId=$accountId',
        error,
        stackTrace,
      );
    }
  }

  bool isCurrentAuthenticationFailure(EmailAuthenticationFailure failure) =>
      failure.generation == _credentialSession.generation &&
      sameNormalizedAddressValue(
        failure.accountJid,
        _requiredPrincipalAddress(),
      );

  Future<void> _handleAuthenticationCompleted(
    DeltaCoreEvent event,
    int generation,
    EmailDeltaRuntime source,
  ) async {
    final evidence = DeltaAuthenticationEvidence.parse(event.data2Text);
    final accountId = event.accountId;
    bool isCurrent() =>
        generation == _credentialSession.generation &&
        identical(source, _transport);
    if (evidence == null || accountId == null || !isCurrent()) {
      return;
    }
    final nativeSession = await source.authenticationSession(
      accountId: accountId,
    );
    if (!isCurrent() || nativeSession != evidence.session) {
      return;
    }
    final String address;
    try {
      address = await _validatedDeltaAccountAddress(accountId);
    } on EmailServiceStoppingException {
      return;
    } on EmailDeltaWorkerRuntimeException {
      if (isCurrent()) rethrow;
      return;
    } on DeltaSafeException {
      if (isCurrent()) rethrow;
      return;
    } on DeltaChatException {
      if (isCurrent()) rethrow;
      return;
    }
    if (!isCurrent() ||
        !sameNormalizedAddressValue(address, evidence.account)) {
      return;
    }
    final key = (evidence.session, evidence.protocol);
    final previous = _authenticationAttempts[key];
    if (previous != null && previous >= evidence.attempt) return;
    _authenticationAttempts[key] = evidence.attempt;
    if (evidence.outcome == DeltaAuthenticationOutcome.authenticated) {
      if (SafeLogging.refreshDiagnosticsEnabled &&
          evidence.protocol == 'imap' &&
          sameNormalizedAddressValue(address, _xmppSelfJidProvider?.call())) {
        SafeLogging.traceRefresh('principal IMAP authenticated');
      }
      _authenticatedNativeSessions[evidence.session] = evidence;
    } else if (evidence.outcome == DeltaAuthenticationOutcome.rejected) {
      _authenticatedNativeSessions.remove(evidence.session);
      if (_activeAccount == null && evidence.protocol == 'configuration') {
        _authenticationEvidenceController.add(evidence);
        return;
      }
      if (sameNormalizedAddressValue(address, _requiredPrincipalAddress())) {
        _authFailureController.add(
          EmailAuthenticationFailure(
            accountJid: address,
            generation: generation,
            evidence: evidence,
          ),
        );
      } else {
        _externalAuthenticationFailures[address] =
            ExternalEmailAccountFailure.authentication;
        await _refreshExternalAccountsSnapshot();
      }
    }
    if (generation == _credentialSession.generation) {
      _authenticationEvidenceController.add(evidence);
    }
  }

  Future<void> authenticateCurrentSession(
    String principalJid, {
    required Duration timeout,
    required Future<void> cancelled,
  }) async {
    final budget = Stopwatch()..start();
    Duration remaining() {
      final value = timeout - budget.elapsed;
      if (value <= Duration.zero) {
        throw TimeoutException('Email authentication timed out');
      }
      return value;
    }

    Future<T> wait<T>(Future<T> operation) => Future.any<T>([
      operation,
      cancelled.then<T>(
        (_) => throw const EmailProvisioningAccountUnavailableException(),
      ),
    ]).timeout(remaining());
    final generation = _credentialSession.generation;
    if (!sameNormalizedAddressValue(
      principalJid,
      _requiredPrincipalAddress(),
    )) {
      throw const EmailServiceMissingRecipientMetadataException();
    }
    final accountId = _transport.primaryAccountId;
    if (accountId == null) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    final nativeSession = await wait(
      _transport.authenticationSession(accountId: accountId),
    );
    if (nativeSession == null) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    final ready = Completer<void>();
    final rejectionOrReady = ready.future.then<DeltaAuthException?>(
      (_) => null,
      onError: (Object error, StackTrace stack) {
        if (error is DeltaAuthException) return error;
        Error.throwWithStackTrace(error, stack);
      },
    );
    final subscription = _authenticationEvidenceController.stream.listen((
      evidence,
    ) {
      if (ready.isCompleted ||
          generation != _credentialSession.generation ||
          evidence.session != nativeSession ||
          !sameNormalizedAddressValue(evidence.account, principalJid)) {
        return;
      }
      if (evidence.outcome == DeltaAuthenticationOutcome.authenticated) {
        ready.complete();
      }
      if (evidence.outcome == DeltaAuthenticationOutcome.rejected) {
        ready.completeError(
          DeltaAuthException(
            operation: 'restore email account',
            message: 'Server rejected authentication',
            evidence: evidence,
          ),
        );
      }
    });
    try {
      final proof = _authenticatedNativeSessions[nativeSession];
      final connectivity = await wait(
        _transport.connectivity(accountId: accountId),
      );
      if (generation != _credentialSession.generation) {
        throw const EmailProvisioningAccountUnavailableException();
      }
      if (proof != null &&
          sameNormalizedAddressValue(proof.account, principalJid) &&
          connectivity != null &&
          connectivity >= _connectivityWorkingMin) {
        return;
      }
      final authentication = () async {
        final rejection = await rejectionOrReady;
        if (rejection != null) throw rejection;
      }();
      await Future.any<void>([
        Future.wait<void>([
          _transport.notifyNetworkAvailable(),
          authentication,
        ]),
        cancelled.then<void>(
          (_) => throw const EmailProvisioningAccountUnavailableException(),
        ),
      ]).timeout(remaining());
      if (generation != _credentialSession.generation) {
        throw const EmailProvisioningAccountUnavailableException();
      }
    } finally {
      await subscription.cancel();
    }
  }

  Future<void> _handleCoreError(
    String? message, {
    required int deltaAccountId,
  }) async {
    final exception = DeltaChatExceptionMapper.fromCoreMessage(
      operation: 'email transport',
      message: message,
    );
    _log.warning('Email transport error (${exception.code}).');
    final accountAddress = await _validatedDeltaAccountAddress(deltaAccountId);
    final principalAddress = _requiredPrincipalAddress();
    if (!sameNormalizedAddressValue(accountAddress, principalAddress)) {
      _externalAccountFailures[accountAddress] = _externalConnectionFailure(
        exception.message,
        code: exception.code,
      );
      await _refreshExternalAccountsSnapshot();
      return;
    }
    final syncMessage = exception.code == DeltaChatErrorCode.network
        ? _l10n.emailSyncMessageDisconnected
        : _l10n.emailSyncMessageRetrying;
    if (exception.code == DeltaChatErrorCode.network) {
      _updateSyncState(
        EmailSyncState.offline(syncMessage, exception: exception),
        source: _EmailSyncSource.coreError,
      );
      return;
    }
    _updateSyncState(
      EmailSyncState.error(syncMessage, exception: exception),
      source: _EmailSyncSource.coreError,
    );
  }

  void _handleSelfNotInGroup(String? message) {
    final details = message?.trim();
    _updateSyncState(
      EmailSyncState.error(
        details?.isNotEmpty == true
            ? details!
            : _l10n.emailSyncMessageGroupMembershipChanged,
      ),
      source: _EmailSyncSource.selfNotInGroup,
    );
  }

  Future<int?> _refreshConnectivityState({
    Stopwatch? recoveryClock,
    _EmailSyncSource source = _EmailSyncSource.unknown,
    bool recoveryCompleted = false,
  }) async {
    final active = _connectivityRefreshTask;
    if (active != null &&
        source == _EmailSyncSource.connectivityChangedEvent &&
        !recoveryCompleted) {
      return active;
    }
    if (_canReuseHealthyConnectivitySample(
      source: source,
      recoveryCompleted: recoveryCompleted,
    )) {
      return _lastConnectivityValue;
    }
    final task = _refreshConnectivityStateExclusive(
      recoveryClock: recoveryClock,
      source: source,
      recoveryCompleted: recoveryCompleted,
    );
    _connectivityRefreshTask = task;
    try {
      return await task;
    } finally {
      if (identical(_connectivityRefreshTask, task)) {
        _connectivityRefreshTask = null;
      }
    }
  }

  bool _canReuseHealthyConnectivitySample({
    required _EmailSyncSource source,
    required bool recoveryCompleted,
  }) {
    if (source != _EmailSyncSource.connectivityChangedEvent ||
        recoveryCompleted ||
        _syncState.status != EmailSyncStatus.ready) {
      return false;
    }
    final connectivity = _lastConnectivityValue;
    final readAt = _lastHealthyConnectivityReadAt;
    if (connectivity == null ||
        connectivity < _connectivityWorkingMin ||
        readAt == null) {
      return false;
    }
    return DateTime.timestamp().difference(readAt) <
        _connectivityHealthyReadReuseWindow;
  }

  Future<int?> _refreshConnectivityStateExclusive({
    Stopwatch? recoveryClock,
    _EmailSyncSource source = _EmailSyncSource.unknown,
    bool recoveryCompleted = false,
  }) async {
    final traceId = _nextTraceId('email.connectivity');
    final stopwatch = Stopwatch()..start();
    final suppressedEvents = _suppressedConnectivityChangedEvents;
    _suppressedConnectivityChangedEvents = 0;
    _traceEmailOperation(
      'email.connectivity',
      'start',
      id: traceId,
      fields: <String, Object?>{
        'source': source.logLabel,
        'recoveryCompleted': recoveryCompleted,
        'runtime': _runtimePhase.name,
        'suppressedConnectivityEvents': suppressedEvents,
      },
    );
    if (!_acceptsRuntimeWork) {
      _traceEmailOperation(
        'email.connectivity',
        'skip',
        id: traceId,
        fields: <String, Object?>{
          'reason': 'runtimeNotRunning',
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return null;
    }
    try {
      final remaining = _remainingRecoveryTime(recoveryClock);
      if (remaining <= Duration.zero) return null;
      final connectivity = await _readTransportConnectivity(
        source: source,
        timeout: remaining < _connectivityProbeTimeout
            ? remaining
            : _connectivityProbeTimeout,
      );
      _traceEmailOperation(
        'email.connectivity',
        'read',
        id: traceId,
        fields: <String, Object?>{
          'source': source.logLabel,
          'connectivity': connectivity,
          'syncStatus': _syncState.status.name,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      if (!_acceptsRuntimeWork) {
        _traceEmailOperation(
          'email.connectivity',
          'skip',
          id: traceId,
          fields: <String, Object?>{
            'reason': 'runtimeStoppedAfterRead',
            'connectivity': connectivity,
            'elapsedMs': stopwatch.elapsedMilliseconds,
          },
        );
        return null;
      }
      if (connectivity == null) {
        _traceEmailOperation(
          'email.connectivity',
          'end',
          id: traceId,
          fields: <String, Object?>{
            'result': 'null',
            'elapsedMs': stopwatch.elapsedMilliseconds,
          },
        );
        return null;
      }
      _recordConnectivitySample(connectivity: connectivity, source: source);
      if (recoveryCompleted && connectivity >= _connectivityWorkingMin) {
        _cancelConnectivityDowngrade();
        _updateSyncState(const EmailSyncState.ready(), source: source);
        _traceEmailOperation(
          'email.connectivity',
          'end',
          id: traceId,
          fields: <String, Object?>{
            'result': 'recoveryCompleted',
            'connectivity': connectivity,
            'syncStatus': _syncState.status.name,
            'elapsedMs': stopwatch.elapsedMilliseconds,
          },
        );
        return connectivity;
      }
      if (connectivity >= _connectivityConnectedMin) {
        _cancelConnectivityDowngrade();
        _updateSyncState(const EmailSyncState.ready(), source: source);
        _traceEmailOperation(
          'email.connectivity',
          'end',
          id: traceId,
          fields: <String, Object?>{
            'result': 'connected',
            'connectivity': connectivity,
            'syncStatus': _syncState.status.name,
            'elapsedMs': stopwatch.elapsedMilliseconds,
          },
        );
        return connectivity;
      }
      if (connectivity >= _connectivityWorkingMin) {
        _cancelConnectivityDowngrade();
        if (_syncState.status == EmailSyncStatus.ready) {
          _traceEmailOperation(
            'email.connectivity',
            'end',
            id: traceId,
            fields: <String, Object?>{
              'result': 'workingAlreadyReady',
              'connectivity': connectivity,
              'syncStatus': _syncState.status.name,
              'elapsedMs': stopwatch.elapsedMilliseconds,
            },
          );
          return connectivity;
        }
        _updateSyncState(
          EmailSyncState.recovering(_l10n.emailSyncMessageSyncing),
          source: source,
        );
        _traceEmailOperation(
          'email.connectivity',
          'end',
          id: traceId,
          fields: <String, Object?>{
            'result': 'workingRecovering',
            'connectivity': connectivity,
            'syncStatus': _syncState.status.name,
            'elapsedMs': stopwatch.elapsedMilliseconds,
          },
        );
        return connectivity;
      }
      if (_syncState.status == EmailSyncStatus.ready) {
        _scheduleConnectivityDowngrade(connectivity);
        _traceEmailOperation(
          'email.connectivity',
          'end',
          id: traceId,
          fields: <String, Object?>{
            'result': 'downgradeScheduled',
            'connectivity': connectivity,
            'syncStatus': _syncState.status.name,
            'elapsedMs': stopwatch.elapsedMilliseconds,
          },
        );
        return connectivity;
      }
      _applyConnectivityState(
        connectivity,
        source: _EmailSyncSource.connectivityApply,
      );
      _traceEmailOperation(
        'email.connectivity',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'connectivity': connectivity,
          'syncStatus': _syncState.status.name,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return connectivity;
    } on TimeoutException {
      _traceEmailOperation(
        'email.connectivity',
        'timeout',
        id: traceId,
        fields: <String, Object?>{
          'source': source.logLabel,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return null;
    } on Exception catch (error, stackTrace) {
      _traceEmailOperation(
        'email.connectivity',
        'error',
        id: traceId,
        fields: <String, Object?>{
          'result': error.runtimeType,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      _log.fine('Failed to refresh email connectivity', error, stackTrace);
      return null;
    }
  }

  void _applyDeviceNetworkLostState({required _EmailSyncSource source}) {
    _cancelConnectivityDowngrade();
    _updateSyncState(
      EmailSyncState.offline(_l10n.emailSyncMessageDisconnected),
      source: source,
    );
  }

  Future<int?> _readTransportConnectivity({
    Duration timeout = _connectivityProbeTimeout,
    required _EmailSyncSource source,
  }) async {
    try {
      final transport = _transport;
      return await _principalDeltaAccountId()
          .then((id) => transport.connectivity(accountId: id))
          .timeout(timeout);
    } on TimeoutException catch (error, stackTrace) {
      _log.warning(
        'Timed out refreshing email connectivity. source=${source.name}',
        error,
        stackTrace,
      );
      rethrow;
    }
  }

  void _scheduleConnectivityDowngrade(int connectivity) {
    if (!_acceptsRuntimeWork) {
      return;
    }
    _pendingConnectivityLevel = connectivity;
    if (_connectivityDowngradeTimer != null) {
      return;
    }
    _connectivityDowngradeTimer = Timer(_connectivityDowngradeGrace, () async {
      _connectivityDowngradeTimer = null;
      final pending = _pendingConnectivityLevel;
      _pendingConnectivityLevel = null;
      if (pending == null) {
        return;
      }
      await _confirmConnectivityDowngrade(pending);
    });
  }

  Future<void> _confirmConnectivityDowngrade(int fallbackConnectivity) async {
    if (!_acceptsRuntimeWork) {
      return;
    }
    try {
      final connectivity = await _readTransportConnectivity(
        source: _EmailSyncSource.connectivityConfirm,
      );
      final connectivityLevel = connectivity ?? fallbackConnectivity;
      _recordConnectivitySample(
        connectivity: connectivityLevel,
        source: _EmailSyncSource.connectivityConfirm,
      );
      if (connectivityLevel >= _connectivityConnectedMin) {
        return;
      }
      if (connectivityLevel >= _connectivityWorkingMin) {
        return;
      }
      _applyConnectivityState(
        connectivityLevel,
        source: _EmailSyncSource.connectivityConfirm,
      );
    } on TimeoutException {
      return;
    } on Exception catch (error, stackTrace) {
      _log.fine('Failed to confirm email connectivity', error, stackTrace);
    }
  }

  void _cancelConnectivityDowngrade() {
    _pendingConnectivityLevel = null;
    _connectivityDowngradeTimer?.cancel();
    _connectivityDowngradeTimer = null;
  }

  void _applyConnectivityState(
    int connectivity, {
    required _EmailSyncSource source,
  }) {
    if (connectivity >= _connectivityConnectingMin) {
      _updateSyncState(
        EmailSyncState.recovering(_l10n.emailSyncMessageConnecting),
        source: source,
      );
      return;
    }
    _updateSyncState(
      EmailSyncState.offline(_l10n.emailSyncMessageDisconnected),
      source: source,
    );
  }

  void _recordConnectivitySample({
    required int connectivity,
    required _EmailSyncSource source,
  }) {
    _lastConnectivityValue = connectivity;
    _lastHealthyConnectivityReadAt = connectivity >= _connectivityWorkingMin
        ? DateTime.timestamp()
        : null;
    _logConnectivitySample(connectivity: connectivity, source: source);
  }

  void _logConnectivitySample({
    required int connectivity,
    required _EmailSyncSource source,
  }) {
    final now = DateTime.timestamp();
    final lastLoggedAt = _lastConnectivityLoggedAt;
    final shouldLog =
        _lastLoggedConnectivityValue == null ||
        _lastLoggedConnectivityValue != connectivity ||
        lastLoggedAt == null ||
        now.difference(lastLoggedAt) > _connectivityLogInterval;
    if (!shouldLog) {
      return;
    }
    _lastLoggedConnectivityValue = connectivity;
    _lastConnectivityLoggedAt = now;
    _log.fine(
      '$_emailConnectivityLogPrefix: '
      '$_emailLogSourceLabel=${source.logLabel}, '
      '$_emailLogValueLabel=$connectivity, '
      '$_emailLogStateLabel=${_syncState.status.name}',
    );
  }

  void _logSyncStateTransition({
    required EmailSyncState previous,
    required EmailSyncState next,
    required _EmailSyncSource source,
  }) {
    final connectivity = _lastConnectivityValue;
    final connectivityLabel = connectivity == null
        ? _emailLogUnknownValue
        : '$connectivity';
    final hasMessage = next.message?.isNotEmpty == true;
    _log.fine(
      '$_emailSyncLogPrefix: '
      '${previous.status.name} -> ${next.status.name}, '
      '$_emailLogSourceLabel=${source.logLabel}, '
      '$_emailLogConnectivityLabel=$connectivityLabel, '
      '$_emailLogHasMessageLabel=$hasMessage',
    );
  }

  Future<void> _handleBackgroundFetchDone() async {
    await _requestEmailCatchUp(_EmailCatchUpReason.backgroundFetchDone);
  }

  Future<void> _handleChannelOverflow() async {
    try {
      await _requestEmailCatchUp(_EmailCatchUpReason.channelOverflow);
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Failed to recover from Delta channel overflow',
        error,
        stackTrace,
      );
      _updateSyncState(
        EmailSyncState.error(_l10n.emailSyncMessageRefreshFailed),
        source: _EmailSyncSource.channelOverflowFailure,
      );
      await _refreshConnectivityState(
        source: _EmailSyncSource.channelOverflowComplete,
      );
    }
  }

  void _updateSyncState(
    EmailSyncState next, {
    _EmailSyncSource source = _EmailSyncSource.unknown,
    bool preserveHistoryImportPromptStatus = true,
    bool preserveHistoryImportAccountAddresses = true,
  }) {
    final updatesImportProgress =
        _syncState.status == EmailSyncStatus.ready &&
        (!preserveHistoryImportPromptStatus ||
            !preserveHistoryImportAccountAddresses);
    if (next.status == EmailSyncStatus.ready &&
        !updatesImportProgress &&
        (!hasActiveSession ||
            !_acceptsRuntimeWork ||
            !_transport.isIoRunning ||
            _lastConnectivityValue == null ||
            _lastConnectivityValue! < _connectivityWorkingMin)) {
      return;
    }
    var resolvedNext = preserveHistoryImportPromptStatus
        ? next.withHistoryImportPromptStatus(
            _syncState.historyImportPromptStatus,
          )
        : next;
    if (preserveHistoryImportAccountAddresses) {
      resolvedNext = resolvedNext.withHistoryImportAccountAddresses(
        _syncState.historyImportAccountAddresses,
      );
    }
    if (_syncState == resolvedNext) return;
    final previous = _syncState;
    _syncState = resolvedNext;
    _syncStateController.add(resolvedNext);
    if (previous.status != EmailSyncStatus.ready &&
        resolvedNext.status == EmailSyncStatus.ready) {
      _readyTransitionController.add(null);
      _emailContentRetryDeferrals.clear();
      _scheduleEmailContentRetryTimer();
      _scheduleVisibleEmailContentPreparation();
    }
    _logSyncStateTransition(
      previous: previous,
      next: resolvedNext,
      source: source,
    );
  }

  void _setEmailHistoryImportPromptStatus(
    EmailHistoryImportPromptStatus status, {
    required _EmailSyncSource source,
  }) {
    _updateSyncState(
      _syncState.withHistoryImportPromptStatus(status),
      source: source,
      preserveHistoryImportPromptStatus: false,
    );
  }

  void _attachTransportListener([EmailDeltaRuntime? transport]) {
    final target = transport ?? _transport;
    if (identical(_listenerTransport, target)) return;
    _detachTransportListener();
    void listener(DeltaCoreEvent event) {
      if (!_canProcessDeltaWork) {
        return;
      }
      if (event.type == DeltaEventCode.authenticationCompleted) {
        unawaited(
          _handleAuthenticationCompleted(
            event,
            _credentialSession.generation,
            target,
          ),
        );
        return;
      }
      if (_shouldDropConnectivityChangedEvent(event)) {
        return;
      }
      final sourcePersistsAppStateInternally =
          target.persistsAppStateInternally;
      _enqueueDeltaOperation(
        () => _handleDeltaEvent(
          event,
          sourcePersistsAppStateInternally: sourcePersistsAppStateInternally,
        ),
        operationName: _deltaQueueOperationNameProcessDeltaEvent,
      );
    }

    target.addEventListener(listener);
    _listenerTransport = target;
    _listenerCallback = listener;
  }

  bool _shouldDropConnectivityChangedEvent(DeltaCoreEvent event) {
    if (DeltaEventType.fromCode(event.type) !=
        DeltaEventType.connectivityChanged) {
      return false;
    }
    if (event.accountId != _transport.primaryAccountId) {
      return false;
    }
    if (_connectivityRefreshTask != null ||
        _canReuseHealthyConnectivitySample(
          source: _EmailSyncSource.connectivityChangedEvent,
          recoveryCompleted: false,
        )) {
      _suppressedConnectivityChangedEvents += 1;
      return true;
    }
    return false;
  }

  void _detachTransportListener({EmailDeltaRuntime? transport}) {
    final attached = _listenerTransport;
    if (attached == null) return;
    if (transport != null && !identical(attached, transport)) return;
    final callback = _listenerCallback;
    if (callback != null) {
      attached.removeEventListener(callback);
    }
    if (identical(_listenerTransport, attached)) {
      _listenerTransport = null;
      _listenerCallback = null;
    }
  }

  void _clearNotificationQueue() {
    _notificationQueue.clear();
  }

  bool _isForegroundKeepaliveOpCurrent(int operationId) =>
      operationId == _foregroundKeepaliveOperationId;

  Future<void> _bootstrapActiveAccountIfNeeded({
    bool projectUnread = true,
  }) async {
    final traceId = _nextTraceId('email.bootstrapActiveAccount');
    final stopwatch = Stopwatch()..start();
    if (!_acceptsRuntimeWork) {
      _traceEmailOperation(
        'email.bootstrapActiveAccount',
        'skip',
        id: traceId,
        fields: <String, Object?>{
          'reason': 'runtimeNotRunning',
          'runtime': _runtimePhase.name,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return;
    }
    final scope = _activeCredentialScope;
    final prefix = _databasePrefix;
    if (scope == null || prefix == null) {
      _traceEmailOperation(
        'email.bootstrapActiveAccount',
        'skip',
        id: traceId,
        fields: <String, Object?>{
          'reason': 'missingScopeOrPrefix',
          'hasScope': scope != null,
          'hasPrefix': prefix != null,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return;
    }
    await _bootstrapFromCoreIfNeeded(
      scope: scope,
      databasePrefix: prefix,
      projectUnread: projectUnread,
      includeMessages: false,
    );
    _traceEmailOperation(
      'email.bootstrapActiveAccount',
      'end',
      id: traceId,
      fields: <String, Object?>{
        'scope': scope,
        'elapsedMs': stopwatch.elapsedMilliseconds,
      },
    );
  }

  Future<void> _bootstrapFromCoreIfNeeded({
    required String scope,
    required String databasePrefix,
    required bool projectUnread,
    bool includeMessages = false,
  }) async {
    final traceId = _nextTraceId('email.bootstrapFromCore');
    final stopwatch = Stopwatch()..start();
    final bootstrapKey = _bootstrapKeyFor(
      scope: scope,
      databasePrefix: databasePrefix,
    );
    final bootstrapped =
        (await _credentialStore.read(key: bootstrapKey)) == true.toString();
    if (bootstrapped) {
      _traceEmailOperation(
        'email.bootstrapFromCore',
        'skip',
        id: traceId,
        fields: <String, Object?>{
          'reason': 'alreadyBootstrapped',
          'scope': scope,
          'includeMessages': includeMessages,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return;
    }
    final existing = _bootstrapFutureForScope(scope);
    if (existing != null) {
      _traceEmailOperation(
        'email.bootstrapFromCore',
        'coalesced',
        id: traceId,
        fields: <String, Object?>{
          'scope': scope,
          'includeMessages': includeMessages,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      await existing;
      return;
    }
    final operationId = _nextBootstrapOperationIdForScope(scope);
    final future = _runBootstrapFromCore(
      scope: scope,
      projectUnread: projectUnread,
      operationId: operationId,
      bootstrapKey: bootstrapKey,
      includeMessages: includeMessages,
    );
    _setBootstrapFutureForScope(scope, future);
    try {
      await future;
      _traceEmailOperation(
        'email.bootstrapFromCore',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'scope': scope,
          'includeMessages': includeMessages,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
    } finally {
      if (identical(_bootstrapFutureForScope(scope), future)) {
        _setBootstrapFutureForScope(scope, null);
      }
    }
  }

  Future<void> _runBootstrapFromCore({
    required String scope,
    required bool projectUnread,
    required int operationId,
    required RegisteredCredentialKey bootstrapKey,
    required bool includeMessages,
  }) async {
    if (!_acceptsRuntimeWork) {
      return;
    }
    if (_syncState.status == EmailSyncStatus.ready) {
      _updateSyncState(
        EmailSyncState.recovering(_l10n.emailSyncMessageHistorySyncing),
        source: _EmailSyncSource.bootstrapStart,
      );
    }
    try {
      final didBootstrap = await _bootstrapFromCoreOnMain(
        includeMessages: includeMessages,
        projectUnread: projectUnread,
      );
      if (operationId != _bootstrapOperationIdForScope(scope) ||
          !_acceptsRuntimeWork) {
        return;
      }
      if (didBootstrap && includeMessages) {
        await _credentialStore.write(key: bootstrapKey, value: true.toString());
      }
      if (operationId != _bootstrapOperationIdForScope(scope) ||
          !_acceptsRuntimeWork) {
        return;
      }
      await _refreshConnectivityState(
        source: _EmailSyncSource.bootstrapComplete,
      );
      await _refreshEmailHistoryImportPromptStatus();
    } on Exception catch (error, stackTrace) {
      if (operationId != _bootstrapOperationIdForScope(scope)) {
        return;
      }
      _log.warning('Email history bootstrap failed', error, stackTrace);
      if (_syncState.status == EmailSyncStatus.ready ||
          _syncState.status == EmailSyncStatus.recovering) {
        _updateSyncState(
          EmailSyncState.recovering(_l10n.emailSyncMessageRetrying),
          source: _EmailSyncSource.bootstrapRetry,
        );
      }
    }
  }

  Future<void> _stopForegroundKeepalive() async {
    _foregroundKeepaliveOperationId++;
    if (!_foregroundKeepaliveEnabled && !_foregroundKeepaliveLeaseAcquired) {
      return;
    }
    final stopwatch = Stopwatch()..start();
    _log.info(
      'Stopping email foreground IO. '
      'enabled=$_foregroundKeepaliveEnabled '
      'transport=${_transport.runtimeType}',
    );
    try {
      _foregroundKeepaliveEnabled = false;
      await _releaseForegroundKeepaliveResources();
    } finally {
      stopwatch.stop();
      _log.info(
        'Stopped email foreground IO. '
        'elapsedMs=${stopwatch.elapsedMilliseconds} '
        'transport=${_transport.runtimeType}',
      );
    }
  }

  Future<bool> _foregroundKeepaliveRuntimeHealthy(
    ForegroundTaskBridge bridge,
  ) async {
    if (!_foregroundKeepaliveEnabled || !_foregroundKeepaliveLeaseAcquired) {
      return false;
    }
    try {
      return await bridge.isRunning();
    } on Exception catch (error, stackTrace) {
      _log.fine(
        'Failed to inspect email foreground keepalive runtime.',
        error,
        stackTrace,
      );
      return false;
    }
  }

  Future<void> _releaseForegroundKeepaliveResources() async {
    if (!_foregroundKeepaliveLeaseAcquired) {
      return;
    }
    _foregroundKeepaliveLeaseAcquired = false;
    await _foregroundBridge?.release(foregroundClientEmailDelta);
  }

  void _startImapSyncLoop() {
    if (!_acceptsRuntimeWork ||
        !hasActiveSession ||
        !_hasLinkedMailboxes ||
        _foregroundKeepaliveEnabled ||
        _transport.isIoRunning ||
        _nativeCleanupPending ||
        _blocksRuntimeReentry) {
      _stopImapSyncLoop();
      return;
    }
    if (_imapSyncLoopToken != null) {
      return;
    }
    final token = Object();
    _imapSyncLoopToken = token;
    _scheduleNextImapSync(token);
  }

  void _stopImapSyncLoop() {
    _imapSyncLoopToken = null;
    _imapSyncTimer?.cancel();
    _imapSyncTimer = null;
  }

  void _scheduleNextImapSync(Object token) {
    if (!_canContinueImapSyncLoop(token)) {
      return;
    }
    final interval = _imapSyncInterval();
    _imapSyncTimer?.cancel();
    _imapSyncTimer = Timer(interval, () async {
      await _runImapSyncTick(token);
    });
  }

  Future<void> _runImapSyncTick(Object token) async {
    if (!_canContinueImapSyncLoop(token)) {
      return;
    }
    if (_transport.isIoRunning) {
      _stopImapSyncLoop();
      return;
    }
    await _runMailboxPoll(
      isStillRelevant: () => _canContinueImapSyncLoop(token),
    );
    _scheduleNextImapSync(token);
  }

  bool _canContinueImapSyncLoop(Object token) =>
      _imapSyncLoopToken == token &&
      _acceptsRuntimeWork &&
      _hasLinkedMailboxes &&
      !_foregroundKeepaliveEnabled &&
      hasActiveSession &&
      !_nativeCleanupPending &&
      !_blocksRuntimeReentry;

  Duration _imapSyncInterval() {
    final capabilities = _imapCapabilities;
    if (!capabilities.idleSupported) {
      return _imapPollIntervalNoIdle;
    }
    if (capabilities.connectionLimit <= _imapConnectionLimitSingle) {
      return _imapSentPollIntervalSingleConnection;
    }
    return capabilities.idleCutoff;
  }

  void _resetImapCapabilities() {
    _imapCapabilities = const EmailImapCapabilities(
      idleSupported: false,
      connectionLimit: _imapConnectionLimitSingle,
      idleCutoff: _imapIdleKeepaliveInterval,
    );
    _imapCapabilitiesCheckedAt = null;
    _imapCapabilitiesResolved = false;
  }

  Future<void> _refreshImapCapabilities({bool force = false}) async {
    final traceId = _nextTraceId('email.imapCapabilities');
    final stopwatch = Stopwatch()..start();
    final now = DateTime.timestamp();
    final lastChecked = _imapCapabilitiesCheckedAt;
    final shouldReuse =
        !force &&
        _imapCapabilitiesResolved &&
        lastChecked != null &&
        now.difference(lastChecked) < _imapCapabilityRefreshInterval;
    if (shouldReuse) {
      _traceEmailOperation(
        'email.imapCapabilities',
        'reuse',
        id: traceId,
        fields: <String, Object?>{
          'force': force,
          'idleSupported': _imapCapabilities.idleSupported,
          'connectionLimit': _imapCapabilities.connectionLimit,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
      return;
    }
    _traceEmailOperation(
      'email.imapCapabilities',
      'start',
      id: traceId,
      fields: <String, Object?>{
        'force': force,
        'resolved': _imapCapabilitiesResolved,
      },
    );
    _imapCapabilities = await _resolveImapCapabilities();
    _imapCapabilitiesCheckedAt = now;
    _imapCapabilitiesResolved = true;
    _traceEmailOperation(
      'email.imapCapabilities',
      'end',
      id: traceId,
      fields: <String, Object?>{
        'force': force,
        'idleSupported': _imapCapabilities.idleSupported,
        'connectionLimit': _imapCapabilities.connectionLimit,
        'idleCutoff': _imapCapabilities.idleCutoff,
        'elapsedMs': stopwatch.elapsedMilliseconds,
      },
    );
  }

  Future<EmailImapCapabilities> _resolveImapCapabilities() async {
    final accountId = await _principalDeltaAccountId();
    final idleFlag = await _readImapConfigBool(
      _imapIdleConfigKey,
      accountId: accountId,
    );
    final idleTimeout = await _readImapConfigInt(
      _imapIdleTimeoutConfigKey,
      accountId: accountId,
    );
    final maxConnections = await _readImapConfigInt(
      _imapMaxConnectionsConfigKey,
      accountId: accountId,
    );
    final accountsActive =
        _transport.accountsActive || _transport.accountsSupported;
    final defaultLimit = accountsActive
        ? _imapConnectionLimitMulti
        : _imapConnectionLimitSingle;
    final idleSupported = idleFlag ?? accountsActive;
    final connectionLimit = _normalizeConnectionLimit(
      maxConnections ?? defaultLimit,
    );
    final idleCutoff = idleTimeout == null
        ? _imapIdleKeepaliveInterval
        : Duration(seconds: idleTimeout);
    return EmailImapCapabilities(
      idleSupported: idleSupported,
      connectionLimit: connectionLimit,
      idleCutoff: idleCutoff,
    );
  }

  Future<bool?> _readImapConfigBool(
    String key, {
    required int accountId,
  }) async {
    final raw = await _transport.getCoreConfig(key, accountId: accountId);
    if (raw == null) {
      return null;
    }
    final normalized = raw.trim().toLowerCase();
    if (_imapConfigBoolTrueValues.contains(normalized)) {
      return true;
    }
    if (_imapConfigBoolFalseValues.contains(normalized)) {
      return false;
    }
    return null;
  }

  Future<int?> _readImapConfigInt(String key, {required int accountId}) async {
    final raw = await _transport.getCoreConfig(key, accountId: accountId);
    if (raw == null) {
      return null;
    }
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed < _imapConnectionLimitSingle) {
      return null;
    }
    return parsed;
  }

  int _normalizeConnectionLimit(int value) {
    if (value < _imapConnectionLimitSingle) {
      return _imapConnectionLimitSingle;
    }
    return value;
  }

  Future<void> _runReconnectCatchUp({String? parentTraceId}) async {
    await _requestEmailCatchUp(
      _EmailCatchUpReason.reconnectCatchUp,
      parentTraceId: parentTraceId,
    );
  }

  Future<void> _runForegroundResumeCatchUp({String? parentTraceId}) async {
    await _requestEmailCatchUp(
      _EmailCatchUpReason.foregroundResume,
      parentTraceId: parentTraceId,
    );
  }

  bool _shouldScheduleReconnectRestart({
    required int? connectivity,
    required _EmailReconnectRestartPolicy restartPolicy,
  }) {
    if (connectivity == null || connectivity >= _connectivityWorkingMin) {
      return false;
    }
    if (restartPolicy == _EmailReconnectRestartPolicy.offlineOnly) {
      return connectivity < _connectivityConnectingMin;
    }
    return true;
  }

  Duration _remainingRecoveryTime(Stopwatch? clock) =>
      _foregroundFetchTimeout - (clock?.elapsed ?? Duration.zero);

  Future<void> _waitForReconnect(Stopwatch? clock) async {
    final remaining = _remainingRecoveryTime(clock);
    if (remaining <= Duration.zero) return;
    await Future<void>.delayed(
      remaining < _reconnectRestartDelay ? remaining : _reconnectRestartDelay,
    );
  }

  Future<void> _scheduleReconnectRestart(
    _EmailReconnectRestartPolicy restartPolicy, {
    Stopwatch? recoveryClock,
  }) async {
    final generation = _credentialSession.generation;
    final epoch = _xmppSessionEpochProvider?.call();
    bool isCurrent() =>
        generation == _credentialSession.generation &&
        epoch == _xmppSessionEpochProvider?.call() &&
        !_nativeCleanupPending &&
        _runtimePhase != _EmailRuntimePhase.disposing;
    final traceId = _nextTraceId('email.reconnectRestart');
    final stopwatch = Stopwatch()..start();
    _traceEmailOperation(
      'email.reconnectRestart',
      'start',
      id: traceId,
      fields: <String, Object?>{
        'policy': restartPolicy.name,
        'runtime': _runtimePhase.name,
        'ioRunning': _transport.isIoRunning,
      },
    );
    await _reconnectRestartQueue.run(() async {
      if (!isCurrent() || !_acceptsRuntimeWork) {
        _traceEmailOperation(
          'email.reconnectRestart',
          'skip',
          id: traceId,
          fields: <String, Object?>{
            'reason': 'runtimeNotRunning',
            'elapsedMs': stopwatch.elapsedMilliseconds,
          },
        );
        return;
      }
      try {
        await _waitForReconnect(recoveryClock);
        if (!isCurrent() || !_acceptsRuntimeWork) {
          return;
        }
        final connectivity = await _refreshConnectivityState(
          source: _EmailSyncSource.reconnectRestart,
          recoveryClock: recoveryClock,
        );
        final restartConnectivity = await _connectivityForRestart(
          connectivity: connectivity,
          restartPolicy: restartPolicy,
          recoveryClock: recoveryClock,
        );
        if (restartConnectivity == null || !isCurrent()) {
          _traceEmailOperation(
            'email.reconnectRestart',
            'skip',
            id: traceId,
            fields: <String, Object?>{
              'reason': 'connectivityRecoveredOrNoRestart',
              'connectivity': connectivity,
              'elapsedMs': stopwatch.elapsedMilliseconds,
            },
          );
          return;
        }
        _log.warning(
          'Email transport did not recover after network available; '
          'restarting. connectivity=$restartConnectivity '
          'policy=${restartPolicy.name}',
        );
        await _stopRuntime();
        if (!isCurrent()) return;
        await start();
        if (!isCurrent()) return;
        await _notifyTransportNetworkAvailable();
        await _bootstrapActiveAccountIfNeeded();
        await _runReconnectCatchUp(parentTraceId: traceId);
        _traceEmailOperation(
          'email.reconnectRestart',
          'end',
          id: traceId,
          fields: <String, Object?>{
            'result': 'restarted',
            'connectivity': restartConnectivity,
            'elapsedMs': stopwatch.elapsedMilliseconds,
          },
        );
      } on Exception catch (error, stackTrace) {
        _traceEmailOperation(
          'email.reconnectRestart',
          'error',
          id: traceId,
          fields: <String, Object?>{
            'result': error.runtimeType,
            'elapsedMs': stopwatch.elapsedMilliseconds,
          },
        );
        _log.warning('Email transport restart failed', error, stackTrace);
      } finally {
        if (isCurrent() && _acceptsRuntimeWork) {
          await _refreshConnectivityState(
            source: _EmailSyncSource.reconnectRestart,
            recoveryClock: recoveryClock,
          );
        }
      }
    });
  }

  Future<int?> _connectivityForRestart({
    Stopwatch? recoveryClock,
    required int? connectivity,
    required _EmailReconnectRestartPolicy restartPolicy,
  }) async {
    if (connectivity == null) {
      return null;
    }
    if (connectivity < _connectivityConnectingMin) {
      return connectivity;
    }
    if (connectivity >= _connectivityWorkingMin) {
      return null;
    }
    if (restartPolicy != _EmailReconnectRestartPolicy.foregroundResume) {
      return null;
    }
    if (!_transport.isIoRunning) {
      return null;
    }
    await _notifyTransportNetworkAvailable();
    await _waitForReconnect(recoveryClock);
    if (!_acceptsRuntimeWork) {
      return null;
    }
    final retryConnectivity = await _refreshConnectivityState(
      source: _EmailSyncSource.reconnectRestart,
      recoveryClock: recoveryClock,
    );
    if (retryConnectivity == null) {
      return null;
    }
    if (retryConnectivity >= _connectivityWorkingMin) {
      await _runReconnectCatchUp();
      return null;
    }
    if (retryConnectivity >= _connectivityConnectingMin &&
        !_transport.isIoRunning) {
      return null;
    }
    return retryConnectivity;
  }

  Future<void> _ensureReady() async {
    if (kEnableDemoChats) {
      return;
    }
    if (_provisioningBlockedScope != null) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    if (_nativeCleanupPending) {
      throw const EmailServiceStoppingException();
    }
    if (_databasePrefix == null || _databasePassphrase == null) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    if (_blocksRuntimeReentry) {
      throw const EmailServiceStoppingException();
    }
    if (!_acceptsRuntimeWork) {
      await start();
    }
  }

  Future<bool> _ensureBackgroundSyncReady() async {
    if (_nativeCleanupPending || _blocksRuntimeReentry || !hasActiveSession) {
      return false;
    }
    await ensureEventChannelActive();
    if (!_acceptsRuntimeWork || _blocksRuntimeReentry) {
      return false;
    }
    return true;
  }

  Future<int> _sendDemoEmailMessage({
    required Chat chat,
    required String body,
    String? subject,
    String? htmlBody,
    bool forwarded = false,
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
    String? quotedStanzaId,
  }) async {
    final normalizedSubject = _normalizeSubject(subject);
    final payload = _outgoingTextPayload(body: body, htmlBody: htmlBody);
    const generator = Uuid();
    final stanzaId = 'demo-email-${generator.v4()}';
    final forwardedFromNormalized = forwardedFromJid?.trim();
    final originalSenderNormalized = forwardedOriginalSenderLabel?.trim();
    final db = await _databaseBuilder();
    final timestamp = await _resolveDemoTimestampForChat(
      db: db,
      jid: chat.chatId,
      candidate: demoNow(),
    );
    final message = Message(
      stanzaID: stanzaId,
      originID: stanzaId,
      senderJid: kDemoSelfJid,
      chatId: chat.chatId,
      body: payload.text,
      htmlBody: payload.htmlBody,
      subject: normalizedSubject,
      replyStanzaId: quotedStanzaId,
      timestamp: timestamp,
      encryptionProtocol: EncryptionProtocol.none,
      acked: false,
      received: false,
      displayed: false,
      pseudoMessageData: forwarded
          ? <String, dynamic>{
              'forwarded': true,
              if (forwardedFromNormalized != null &&
                  forwardedFromNormalized.isNotEmpty)
                'forwardedFromJid': forwardedFromNormalized,
              if (originalSenderNormalized != null &&
                  originalSenderNormalized.isNotEmpty)
                'forwardedOriginalSenderLabel': originalSenderNormalized,
            }
          : null,
    );
    await db.saveMessage(message, selfJid: kDemoSelfJid);
    final recipientAddress = _recipientAddressForChat(chat);
    _reportSuccessfulEmailAddresses(
      recipientAddress: recipientAddress,
      senderAddress: kDemoSelfJid,
      principalAddress: kDemoSelfJid,
    );
    unawaited(
      Future<void>.delayed(
        const Duration(milliseconds: 500),
        () => db.markMessageAcked(stanzaId, chatId: chat.chatId),
      ),
    );
    return timestamp.millisecondsSinceEpoch;
  }

  Future<int> _sendDemoEmailAttachment({
    required Chat chat,
    required EmailAttachment attachment,
    String? subject,
    String? htmlCaption,
    bool forwarded = false,
    String? forwardedFromJid,
    String? forwardedOriginalSenderLabel,
    String? quotedStanzaId,
  }) async {
    final normalizedSubject = _normalizeSubject(subject);
    final payload = _outgoingTextPayload(
      body: attachment.caption,
      htmlBody: htmlCaption,
    );
    const generator = Uuid();
    final metadataId = attachment.metadataId ?? generator.v4();
    final stanzaId = 'demo-email-${generator.v4()}';
    final db = await _databaseBuilder();
    final timestamp = await _resolveDemoTimestampForChat(
      db: db,
      jid: chat.chatId,
      candidate: demoNow(),
    );
    final metadata = FileMetadataData(
      id: metadataId,
      filename: attachment.fileName,
      path: attachment.path,
      mimeType: attachment.mimeType,
      sizeBytes: attachment.sizeBytes,
      width: attachment.width,
      height: attachment.height,
      sourceUrls: [Uri.file(attachment.path).toString()],
    );
    final forwardedFromNormalized = forwardedFromJid?.trim();
    final originalSenderNormalized = forwardedOriginalSenderLabel?.trim();
    final message = Message(
      stanzaID: stanzaId,
      originID: stanzaId,
      senderJid: kDemoSelfJid,
      chatId: chat.chatId,
      body: payload.text,
      htmlBody: payload.htmlBody,
      subject: normalizedSubject,
      replyStanzaId: quotedStanzaId,
      timestamp: timestamp,
      encryptionProtocol: EncryptionProtocol.none,
      acked: false,
      received: false,
      displayed: false,
      fileMetadataID: metadataId,
      pseudoMessageData: forwarded
          ? <String, dynamic>{
              'forwarded': true,
              if (forwardedFromNormalized != null &&
                  forwardedFromNormalized.isNotEmpty)
                'forwardedFromJid': forwardedFromNormalized,
              if (originalSenderNormalized != null &&
                  originalSenderNormalized.isNotEmpty)
                'forwardedOriginalSenderLabel': originalSenderNormalized,
            }
          : null,
    );
    await db.saveFileMetadata(metadata);
    await db.saveMessage(message, selfJid: kDemoSelfJid);
    final recipientAddress = _recipientAddressForChat(chat);
    _reportSuccessfulEmailAddresses(
      recipientAddress: recipientAddress,
      senderAddress: kDemoSelfJid,
      principalAddress: kDemoSelfJid,
    );
    unawaited(
      Future<void>.delayed(
        const Duration(milliseconds: 500),
        () => db.markMessageAcked(stanzaId, chatId: chat.chatId),
      ),
    );
    return timestamp.millisecondsSinceEpoch;
  }

  Future<DateTime> _resolveDemoTimestampForChat({
    required XmppDatabase db,
    required String jid,
    required DateTime candidate,
  }) async {
    final messages = await db.getChatMessages(jid, start: 0, end: 1);
    final DateTime? lastTimestamp = messages.isNotEmpty
        ? messages.first.timestamp
        : null;
    if (lastTimestamp == null || candidate.isAfter(lastTimestamp)) {
      return candidate;
    }
    return lastTimestamp.add(const Duration(minutes: 1));
  }

  Future<String?> _notificationBody({
    required XmppDatabase db,
    required Message message,
    required AppLocalizations l10n,
  }) async {
    final text = message.emailPreviewText;
    if (text != null) {
      return text;
    }
    final messageId = message.stanzaID;
    if (messageId.isNotEmpty) {
      var attachments = await db.getMessageAttachments(
        messageId,
        chatId: message.chatId,
      );
      if (attachments.isNotEmpty) {
        final transportGroupId = attachments.first.transportGroupId?.trim();
        if (transportGroupId != null && transportGroupId.isNotEmpty) {
          attachments = await db.getMessageAttachmentsForGroup(
            transportGroupId,
            chatId: message.chatId,
          );
        }
        final ordered = attachments.whereType<MessageAttachmentData>().toList(
          growable: false,
        )..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
        final metadata = await db.getFileMetadata(ordered.first.fileMetadataId);
        if (metadata == null) {
          return l10n.notificationAttachmentLabel;
        }
        final filename = metadata.filename.trim();
        return filename.isEmpty
            ? l10n.notificationAttachmentLabel
            : l10n.notificationAttachmentLabelWithName(filename);
      }
    }
    final metadataId = message.fileMetadataID;
    if (metadataId == null) {
      return null;
    }
    final metadata = await db.getFileMetadata(metadataId);
    if (metadata == null) {
      return l10n.notificationAttachmentLabel;
    }
    final filename = metadata.filename.trim();
    return filename.isEmpty
        ? l10n.notificationAttachmentLabel
        : l10n.notificationAttachmentLabelWithName(filename);
  }

  String? get selfSenderJid => _transport.selfJid;

  String? _selfSenderJidForAccount(int accountId) =>
      _transport.selfJidForAccount(accountId);

  Future<
    ({
      Map<String, Chat> chatByJid,
      Map<String, List<_ResolvedFanOutTarget>> targetsByChatJid,
      List<_ResolvedFanOutTarget> unresolved,
    })
  >
  _resolveFanOutTargets(
    List<EmailRecipientIntent> targets, {
    required String accountAddress,
  }) async {
    final chatByJid = <String, Chat>{};
    final targetsByChatJid = <String, List<_ResolvedFanOutTarget>>{};
    final unresolved = <_ResolvedFanOutTarget>[];
    final pending = <ComposerRecipientKey, EmailRecipientIntent>{};
    final spellings = <String, String>{};
    for (final target in targets) {
      final address = emailDeliveryAddress(target.address);
      if (address == null ||
          spellings.putIfAbsent(address.toLowerCase(), () => address) !=
              address ||
          !sameEmailDeliveryAddress(
            pending.putIfAbsent(target.recipientKey, () => target).address,
            address,
          )) {
        throw const EmailServiceMissingRecipientMetadataException();
      }
    }
    final entries = pending.entries.toList(growable: false);
    final chatsByKey = <ComposerRecipientKey, Chat?>{};
    for (var index = 0; index < entries.length; index += _fanOutConcurrentOps) {
      final chunk = entries.skip(index).take(_fanOutConcurrentOps).toList();
      final results = await Future.wait(
        chunk.map(
          (entry) async => MapEntry(
            entry.key,
            await _resolveFanOutIntent(
              entry.value,
              accountAddress: accountAddress,
            ),
          ),
        ),
      );
      for (final result in results) {
        chatsByKey[result.key] = result.value;
      }
    }
    for (final target in targets) {
      final resolved = _ResolvedFanOutTarget(
        intent: target,
        chat: chatsByKey[target.recipientKey],
      );
      final chat = resolved.chat;
      if (chat == null) {
        unresolved.add(resolved);
        continue;
      }
      chatByJid.putIfAbsent(chat.chatId, () => chat);
      targetsByChatJid.putIfAbsent(chat.chatId, () => []).add(resolved);
    }
    return (
      chatByJid: chatByJid,
      targetsByChatJid: targetsByChatJid,
      unresolved: unresolved,
    );
  }

  Future<Chat?> _resolveFanOutIntent(
    EmailRecipientIntent target, {
    required String accountAddress,
  }) async {
    final sourceChatId = target.sourceChatId?.trim();
    final normalizedTarget = normalizedAddressValue(target.address);
    if (sourceChatId != null && sourceChatId.isNotEmpty) {
      if (normalizedTarget == null) {
        return null;
      }
      final db = await _databaseBuilder();
      final stored = await db.getChat(sourceChatId);
      final storedPeerJid = normalizedAddressValue(stored?.peerJid);
      if (stored == null ||
          stored.type != ChatType.chat ||
          storedPeerJid == null ||
          !sameNormalizedAddressValue(stored.accountJid, accountAddress) ||
          !sameNormalizedAddressValue(storedPeerJid, normalizedTarget)) {
        return null;
      }
      return _storedEmailOutboundChat(chatId: stored.chatId);
    }
    final chat = await ensureChatForAccountAddress(
      accountAddress: accountAddress,
      address: target.address,
      displayName: target.displayName,
      provisional: true,
    );
    if (!sameNormalizedAddressValue(chat.accountJid, accountAddress) ||
        !sameNormalizedAddressValue(chat.peerJid, normalizedTarget)) {
      return null;
    }
    return chat;
  }

  List<MessageParticipantData> _shareParticipants({
    required String shareId,
    required Iterable<Chat> chats,
    Iterable<MessageParticipantData> existingParticipants = const [],
  }) {
    final participants = <String, MessageParticipantData>{};
    for (final participant in existingParticipants) {
      participants[participant.contactJid] = participant;
    }
    for (final chat in chats) {
      final accountJid = normalizedAddressValue(chat.accountJid);
      if (accountJid == null || accountJid.isDeltaPlaceholderJid) {
        throw StateError('Email share chat has no account identity.');
      }
      participants[accountJid] = MessageParticipantData(
        shareId: shareId,
        contactJid: accountJid,
        role: MessageParticipantRole.sender,
      );
      participants.putIfAbsent(
        chat.chatId,
        () => MessageParticipantData(
          shareId: shareId,
          contactJid: chat.chatId,
          role: MessageParticipantRole.recipient,
        ),
      );
    }
    return participants.values.toList();
  }

  Future<Chat> _waitForChat(int chatId, {required int accountId}) async {
    final db = await _databaseBuilder();

    final existing = await db.getChatByDeltaChatId(
      chatId,
      accountId: accountId,
    );
    if (existing != null) {
      return existing;
    }

    try {
      final chat = await db
          .watchChatByDeltaChatId(chatId, accountId: accountId)
          .where((chat) => chat != null)
          .cast<Chat>()
          .first
          .timeout(const Duration(seconds: 10));
      return chat;
    } on TimeoutException {
      throw const EmailServiceChatPersistTimeoutException();
    }
  }

  static Map<String, String> _defaultConnectionConfig(
    String address,
    EndpointConfig config,
  ) {
    final configValues = <String, String>{
      _showEmailsConfigKey: _showEmailsAllValue,
      ...EmailDeltaRuntime.requiredCoreConfig,
    };
    final normalizedAddress = address.trim();
    final localPart =
        _localPartFromAddress(normalizedAddress) ?? normalizedAddress;
    final smtpHost = config.smtpHost?.trim();
    final imapHost = config.imapHost?.trim();
    final fallbackHost = _connectionHostFor(normalizedAddress, config);
    final sendHost = (smtpHost != null && smtpHost.isNotEmpty)
        ? smtpHost
        : fallbackHost;
    final mailHost = (imapHost != null && imapHost.isNotEmpty)
        ? imapHost
        : fallbackHost;
    final sendPortValue = config.smtpPort > _portUnsetValue
        ? config.smtpPort
        : EndpointConfig.defaultSmtpPort;
    final sendSecurityMode = _securityModeForPort(
      port: sendPortValue,
      implicitTlsPort: EndpointConfig.defaultSmtpPort,
    );
    configValues
      ..[_sendServerConfigKey] = sendHost
      ..[_sendPortConfigKey] = sendPortValue.toString()
      ..[_sendSecurityConfigKey] = sendSecurityMode
      ..[_sendUserConfigKey] = localPart;
    final mailPortValue = config.imapPort > _portUnsetValue
        ? config.imapPort
        : EndpointConfig.defaultImapPort;
    final mailSecurityMode = _securityModeForPort(
      port: mailPortValue,
      implicitTlsPort: EndpointConfig.defaultImapPort,
    );
    configValues
      ..[_mailServerConfigKey] = mailHost
      ..[_mailPortConfigKey] = mailPortValue.toString()
      ..[_mailSecurityConfigKey] = mailSecurityMode
      ..[_mailUserConfigKey] = localPart;
    final stagedImap = HostedTransport.imap.stagingEndpoint(normalizedAddress);
    final stagedSmtp = HostedTransport.smtp.stagingEndpoint(normalizedAddress);
    if (stagedImap != null && stagedSmtp != null) {
      configValues
        ..[_mailServerConfigKey] = stagedImap.host
        ..[_mailPortConfigKey] = stagedImap.port.toString()
        ..[_mailSecurityConfigKey] = stagedImap.directTls ? '1' : '2'
        ..[_sendServerConfigKey] = stagedSmtp.host
        ..[_sendPortConfigKey] = stagedSmtp.port.toString()
        ..[_sendSecurityConfigKey] = stagedSmtp.directTls ? '1' : '2';
    }
    return configValues;
  }

  static String _securityModeForPort({
    required int port,
    required int implicitTlsPort,
  }) => port == implicitTlsPort ? _securityModeSsl : _securityModeStartTls;

  static String _connectionHostFor(String address, EndpointConfig config) {
    final customHost = config.smtpHost?.trim();
    if (customHost != null && customHost.isNotEmpty) {
      return customHost;
    }
    final domain = _domainFromAddress(address) ?? config.domain;
    if (domain.isEmpty) {
      throw const EmailProvisioningConfigurationException();
    }
    return domain;
  }

  static String? _domainFromAddress(String address) {
    final domain = addressDomainPart(address)?.toLowerCase();
    return domain == null || domain.isEmpty ? null : domain;
  }

  static String? _localPartFromAddress(String address) {
    final normalized = normalizeAddress(address);
    if (normalized == null) return null;
    final localPart = addressAutocompleteParts(normalized)?.localPart;
    if (localPart != null) {
      return localPart;
    }
    if (addressDomainPart(normalized) != null) {
      return null;
    }
    return normalized;
  }

  static String _mdnsConfigValue(bool enabled) =>
      enabled ? _mdnsEnabledValue : _mdnsDisabledValue;

  Future<Set<int>> _applyEmailReadReceiptPreference({
    Iterable<int>? accountIds,
    bool? enabled,
  }) async {
    if (!hasActiveSession) {
      return const <int>{};
    }
    final List<int> resolvedAccountIds;
    try {
      resolvedAccountIds = _usableDeltaAccountIds(
        accountIds ?? await _transport.accountIds(),
      );
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      _log.fine('Email read-receipt config deferred.', error, stackTrace);
      return const <int>{};
    } on DeltaSafeException catch (error, stackTrace) {
      _log.fine('Email read-receipt config deferred.', error, stackTrace);
      return const <int>{};
    }
    final value = _mdnsConfigValue(enabled ?? _emailReadReceiptsEnabled);
    final appliedAccountIds = <int>{};
    for (final accountId in resolvedAccountIds) {
      final applied = await _runLinkedAccountFailureIsolated(
        accountId: accountId,
        operation: 'apply email read receipt preference',
        body: () => _transport.setCoreConfig(
          key: _mdnsEnabledConfigKey,
          value: value,
          accountId: accountId,
        ),
      );
      if (applied) appliedAccountIds.add(accountId);
    }
    return appliedAccountIds;
  }

  Future<List<int>> _deltaConfigAccountIds({
    Iterable<int>? accountIds,
    required String deferredLogMessage,
  }) async {
    if (!hasActiveSession && accountIds == null) {
      return const <int>[];
    }
    try {
      return _usableDeltaAccountIds(
        accountIds ?? await _transport.accountIds(),
      );
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      _log.fine(deferredLogMessage, error, stackTrace);
      return const <int>[];
    } on DeltaSafeException catch (error, stackTrace) {
      _log.fine(deferredLogMessage, error, stackTrace);
      return const <int>[];
    }
  }

  Future<bool> _applyDeltaDownloadLimit({Iterable<int>? accountIds}) async {
    final resolvedAccountIds = await _deltaConfigAccountIds(
      accountIds: accountIds,
      deferredLogMessage: 'Email download limit config deferred.',
    );
    if (resolvedAccountIds.isEmpty) {
      return false;
    }
    final appliedAccountIds = <int>{};
    for (final accountId in resolvedAccountIds) {
      if (!appliedAccountIds.add(accountId)) {
        continue;
      }
      await _setRequiredDeltaCoreConfig(
        key: 'fetch_spam',
        value: '1',
        accountId: accountId,
      );
      await _setRequiredDeltaCoreConfig(
        key: _downloadLimitConfigKey,
        value: _downloadLimitBytes.toString(),
        accountId: accountId,
      );
    }
    return true;
  }

  Future<void> _requireDeltaDownloadLimit({
    required Iterable<int> accountIds,
  }) async {
    if (await _applyDeltaDownloadLimit(accountIds: accountIds)) {
      return;
    }
    throw const EmailServiceExistingHistoryImportUnsupportedException();
  }

  Future<void> _applyNormalExistingHistoryImportPolicy({
    required Iterable<int> accountIds,
  }) async {
    final epoch = _deltaOperationQueueEpoch;
    for (final accountId in _usableDeltaAccountIds(accountIds)) {
      if (epoch != _deltaOperationQueueEpoch || _blocksRuntimeReentry) return;
      await _runLinkedAccountFailureIsolated(
        accountId: accountId,
        operation: 'restore normal email history fetching',
        body: () => _disableExistingHistoryImport(accountId),
      );
    }
  }

  Future<void> _setRequiredDeltaCoreConfig({
    required String key,
    required String value,
    required int accountId,
  }) async {
    await _transport.setCoreConfig(
      key: key,
      value: value,
      accountId: accountId,
    );
    final configured = await _transport.getCoreConfig(
      key,
      accountId: accountId,
    );
    if (configured?.trim() != value) {
      throw DeltaStateException(
        'Delta config $key readback mismatch for accountId=$accountId.',
      );
    }
  }

  String _recipientAddressForChat(Chat chat) {
    final peerJid = normalizedAddressValue(chat.peerJid);
    if (peerJid == null || peerJid.isDeltaPlaceholderJid) {
      throw const EmailServiceMissingRecipientMetadataException();
    }
    return peerJid;
  }

  Future<Chat> _storedEmailChat({required String chatId}) async {
    final chat = await _storedDirectChat(chatId: chatId);
    if (!chat.supportsEmail) {
      throw StateError('Chat has no email support.');
    }
    return chat;
  }

  Future<Chat> _storedEmailOutboundChat({required String chatId}) async {
    final chat = await _storedDirectChat(chatId: chatId);
    if (chat.defaultTransport.isEmail) {
      return chat;
    }
    final principalAddress = _requiredPrincipalAddress();
    if (!chat.supportsEmailOutboundOverrideForDomain(
      addressDomainPart(principalAddress),
    )) {
      throw StateError('Chat does not support email sending.');
    }
    return chat;
  }

  Future<Chat> _storedDirectChat({required String chatId}) async {
    final db = await _databaseBuilder();
    final chat = await db.getChat(chatId);
    if (chat == null) {
      throw StateError('Chat does not exist.');
    }
    if (chat.type != ChatType.chat) {
      throw StateError('Chat is not a direct conversation.');
    }
    final accountJid = normalizedAddressValue(chat.accountJid);
    final peerJid = normalizedAddressValue(chat.peerJid);
    if (accountJid == null ||
        accountJid.isDeltaPlaceholderJid ||
        peerJid == null ||
        peerJid.isDeltaPlaceholderJid) {
      throw StateError('Direct chat identity is unavailable.');
    }
    return chat;
  }

  Future<Chat> sharedSentMessageOwner(Message message, Chat viewer) async {
    final db = await _databaseBuilder();
    return db.transaction(() async {
      final stored = await db.getMessageByStanzaID(
        message.stanzaID,
        chatId: message.chatId,
      );
      final owner = await db.getChat(message.chatId);
      if (stored == null ||
          owner == null ||
          stored.retracted ||
          stored.deltaAccountId != message.deltaAccountId ||
          stored.deltaMsgId != message.deltaMsgId ||
          await _sharedSentRecipient((chat: owner, message: stored), viewer) ==
              null) {
        throw const FormatException('Shared email recipient is unavailable.');
      }
      return owner;
    });
  }

  Future<String?> _sharedSentRecipient(
    ({Chat chat, Message message}) source,
    Chat viewer,
  ) async {
    final accountId = source.message.deltaAccountId;
    final nativeId = source.message.deltaMsgId;
    if (accountId == null ||
        nativeId == null ||
        source.chat.type != ChatType.chat ||
        !source.chat.supportsEmail ||
        viewer.type != ChatType.chat ||
        !viewer.supportsEmail ||
        !sameNormalizedAddressValue(
          source.chat.accountJid,
          viewer.accountJid,
        ) ||
        !source.message.isFromAccount(viewer.accountJid)) {
      return null;
    }
    final db = await _databaseBuilder();
    final share = await db.getShareIdForDeltaMessage(
      nativeId,
      deltaAccountId: accountId,
    );
    if (share == null ||
        share != 'mailbox:$accountId:$nativeId' ||
        !(await db.getParticipantsForShare(share)).any(
          (p) =>
              p.contactJid == viewer.chatId &&
              p.role == MessageParticipantRole.recipient,
        )) {
      return null;
    }
    final recipient = await db.getChat(viewer.chatId);
    if (recipient == null ||
        recipient.type != ChatType.chat ||
        recipient.isDetachedArchive ||
        !recipient.supportsEmail ||
        !sameNormalizedAddressValue(
          recipient.accountJid,
          source.chat.accountJid,
        ) ||
        !sameNormalizedAddressValue(recipient.peerJid, viewer.peerJid)) {
      return null;
    }
    return MessageTransport.email.addressKey(recipient.peerJid);
  }

  Future<void> _validateStoredReplyTarget(
    Chat target,
    ({Chat chat, Message message}) source,
  ) async {
    if (target.canReceiveReplyFrom(
      sourceChat: source.chat,
      principalAccountJid: _requiredPrincipalAddress(),
    )) {
      return;
    }
    if (await _sharedSentRecipient(source, target) == null) {
      throw const EmailServiceCrossAccountReplyUnavailableException();
    }
  }

  Future<({Chat chat, Message message})> _storedReplySource(
    Message candidate,
  ) async {
    final Message? storedMessage;
    if (candidate.isEmailBacked) {
      storedMessage = await _resolveStoredEmailReplyProjection(candidate);
    } else {
      final db = await _databaseBuilder();
      final stored = await db.getMessageByStanzaID(
        candidate.stanzaID,
        chatId: candidate.chatId,
      );
      storedMessage = stored?.chatId == candidate.chatId ? stored : null;
    }
    if (storedMessage == null ||
        storedMessage.retracted ||
        storedMessage.isEmailBacked != candidate.isEmailBacked) {
      throw const EmailServiceCrossAccountReplyUnavailableException();
    }
    final chat = await _storedEmailOutboundChat(chatId: storedMessage.chatId);
    return (chat: chat, message: storedMessage);
  }

  Future<({Chat chat, Message message})> _storedReplySourceById(
    String messageId, {
    required String chatId,
  }) async {
    final db = await _databaseBuilder();
    final message = await db.getMessageByStanzaID(messageId, chatId: chatId);
    if (message == null) {
      throw const EmailServiceCrossAccountReplyUnavailableException();
    }
    return _storedReplySource(message);
  }

  Message _preferredStoredEmailProjection(List<Message> messages) {
    var preferred = messages.first;
    var preferredRank = preferred.emailContentCompletenessRank;
    for (final candidate in messages.skip(1)) {
      final candidateRank = candidate.emailContentCompletenessRank;
      if (candidateRank > preferredRank) {
        preferred = candidate;
        preferredRank = candidateRank;
      }
    }
    return preferred;
  }

  void _validateEmailFanOutQuoteTarget({
    required Chat targetChat,
    required Chat sourceChat,
  }) {
    if (targetChat.type == ChatType.chat &&
        sourceChat.type == ChatType.chat &&
        normalizedAddressValue(targetChat.peerJid) != null &&
        normalizedAddressValue(sourceChat.peerJid) != null &&
        sameNormalizedAddressValue(
          targetChat.accountJid,
          sourceChat.accountJid,
        )) {
      return;
    }
    _validateEmailReplyTarget(targetChat: targetChat, sourceChat: sourceChat);
  }

  void _validateEmailReplyTarget({
    required Chat targetChat,
    required Chat sourceChat,
  }) {
    if (!targetChat.canReceiveReplyFrom(
      sourceChat: sourceChat,
      principalAccountJid: _requiredPrincipalAddress(),
    )) {
      throw const EmailServiceCrossAccountReplyUnavailableException();
    }
  }

  String _requiredEmailReplyWireId(Message message) {
    final messageId = genuineEmailMessageId(message.originID);
    if (messageId == null) {
      throw const EmailServiceCrossAccountReplyUnavailableException();
    }
    return messageId;
  }

  String? _normalizeDisplayName(String? displayName) {
    if (displayName == null) {
      return null;
    }
    final String trimmed = displayName.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }

  String _displayNameForAddress(String address, {String? displayName}) {
    final String? normalizedDisplayName = _normalizeDisplayName(displayName);
    if (normalizedDisplayName != null) {
      return normalizedDisplayName;
    }
    final String? localPart = addressAutocompleteParts(
      normalizedAddressValue(address),
    )?.localPart;
    if (localPart != null) {
      return localPart;
    }
    return address;
  }

  RegisteredCredentialKey _addressKeyForScope(String scope) {
    return _credentialSession.scopeState(scope).addressKey;
  }

  RegisteredCredentialKey _passwordKeyForScope(String scope) {
    return _credentialSession.scopeState(scope).passwordKey;
  }

  RegisteredCredentialKey _provisionedKeyForScope(String scope) {
    return _credentialSession.scopeState(scope).provisionedKey;
  }

  RegisteredCredentialKey _connectionOverrideKeyForScope(String scope) {
    return _credentialSession.scopeState(scope).connectionOverrideKey;
  }

  RegisteredCredentialKey _bootstrapKeyFor({
    required String scope,
    required String databasePrefix,
  }) {
    return _credentialSession.scopeState(scope).bootstrapKeyFor(databasePrefix);
  }

  String _scopeForJid(String jid) => normalizedAddressKeyOrEmpty(jid);

  String _requireActiveScope() {
    final scope = _activeCredentialScope;
    if (scope != null) {
      return scope;
    }
    throw const EmailProvisioningAccountUnavailableException();
  }

  Future<void> _updateActiveChatDeltaReference({
    required Chat chat,
    required int deltaAccountId,
    required int deltaChatId,
    required String emailAddress,
  }) async {
    final accountJid = normalizedAddressValue(chat.accountJid);
    final peerJid = normalizedAddressValue(chat.peerJid);
    if (accountJid == null ||
        peerJid == null ||
        !sameNormalizedAddressValue(peerJid, emailAddress)) {
      throw StateError('Email chat identity changed during Delta binding.');
    }
    final account = await _validatedDeltaAccountAddress(deltaAccountId);
    if (!sameNormalizedAddressValue(accountJid, account)) {
      throw StateError('Delta account does not own the email chat.');
    }
    if (chat.deltaChatId == deltaChatId &&
        chat.emailAddress == peerJid &&
        chat.emailFromAddress == accountJid) {
      return;
    }
    await _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      await db.updateChat(
        chatId: chat.chatId,
        changes: ChatsCompanion(
          deltaChatId: Value(deltaChatId),
          emailAddress: Value(peerJid),
          emailFromAddress: Value(accountJid),
        ),
      );
    });
  }

  Future<void> _hydrateAccountAddress({
    required String address,
    required int deltaAccountId,
  }) async {
    final normalizedAddress = normalizedAddressValue(address);
    if (normalizedAddress == null || normalizedAddress.isDeltaPlaceholderJid) {
      throw const EmailProvisioningMissingAddressException();
    }
    _transport.hydrateAccountAddress(
      address: normalizedAddress,
      accountId: deltaAccountId,
    );
    await _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      final xmppSelfJid = _xmppSelfJidProvider?.call();
      await db.replaceDeltaPlaceholderSelfJids(
        deltaAccountId: deltaAccountId,
        resolvedAddress: normalizedAddress,
        placeholderJids: deltaPlaceholderJids,
        selfJid: xmppSelfJid,
        emailSelfJid: normalizedAddress,
      );
    });
  }

  Future<_EmailAccountBinding> _accountBindingForScope({
    required String scope,
  }) async {
    final String? address;
    if (_activeCredentialScope == scope) {
      address = _activeAccount?.address;
    } else {
      address = await _credentialStore.read(key: _addressKeyForScope(scope));
    }
    final normalizedAddress = normalizedAddressValue(address);
    if (normalizedAddress == null) {
      throw const EmailProvisioningMissingAddressException();
    }
    return _accountBindingForAddress(normalizedAddress);
  }

  Future<int> _principalDeltaAccountId() async {
    final scope = _requireActiveScope();
    final binding = await _accountBindingForScope(scope: scope);
    return binding.deltaAccountId;
  }

  Future<_EmailAccountBinding> _accountBindingForChat(Chat chat) async {
    final accountJid = normalizedAddressValue(chat.accountJid);
    final peerJid = normalizedAddressValue(chat.peerJid);
    if (accountJid == null || peerJid == null || chat.type != ChatType.chat) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    final binding = await _accountBindingForAddress(accountJid);
    return binding;
  }

  Future<_EmailAccountBinding> _accountBindingForAddress(String address) async {
    final normalizedAddress = normalizedAddressValue(
      validatedEmailAddress(address),
    );
    if (normalizedAddress == null) {
      throw const EmailProvisioningMissingAddressException();
    }
    final principalAddress = normalizedAddressValue(_activeAccount?.address);
    final principalAccountId = principalDeltaAccountId;
    if (normalizedAddress == principalAddress) {
      if (principalAccountId == null ||
          principalAccountId <= DeltaAccountDefaults.legacyId ||
          !(await _transport.accountIds()).contains(principalAccountId)) {
        throw const EmailProvisioningAccountUnavailableException();
      }
      final configuredAddress = await _validatedDeltaAccountAddress(
        principalAccountId,
      );
      if (configuredAddress != principalAddress) {
        throw const EmailProvisioningAccountUnavailableException();
      }
      return _EmailAccountBinding(
        address: configuredAddress,
        deltaAccountId: principalAccountId,
      );
    }
    final matches = <_EmailAccountBinding>[];
    for (final accountId in _usableDeltaAccountIds(
      await _transport.accountIds(),
    )) {
      if (accountId == principalAccountId) {
        continue;
      }
      String? accountAddress;
      try {
        if ((await _transport.getCoreConfig(
              ExternalEmailProvider.correctedLinkConfigKey,
              accountId: accountId,
            ))?.isNotEmpty ==
            true) {
          continue;
        }
        await _guardDeltaOperation(
          operation: 'open exact email account',
          body: () => _transport.ensureAccountSession(accountId),
        );
        accountAddress = await _nativeMailboxAddress(
          accountId,
          requestedAddress: normalizedAddress,
        );
      } on EmailProvisioningAccountUnavailableException {
        rethrow;
      } on EmailProvisioningException {
        accountAddress = null;
      } on DeltaChatException {
        accountAddress = null;
      } on EmailDeltaWorkerRuntimeException {
        accountAddress = null;
      } on DeltaSafeException {
        accountAddress = null;
      }
      if (accountAddress == null) {
        if (sameNormalizedAddressValue(
          _transport.selfJidForAccount(accountId),
          normalizedAddress,
        )) {
          throw const EmailProvisioningAccountUnavailableException();
        }
        continue;
      }
      if (accountAddress == normalizedAddress) {
        matches.add(
          _EmailAccountBinding(
            address: accountAddress,
            deltaAccountId: accountId,
          ),
        );
      }
    }
    if (matches.length != 1) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    await _hydrateAccountAddress(
      address: matches.single.address,
      deltaAccountId: matches.single.deltaAccountId,
    );
    return matches.single;
  }

  Future<String> _validatedDeltaAccountAddress(int accountId) async {
    await _guardDeltaOperation(
      operation: 'open exact email account',
      body: () => _transport.ensureAccountSession(accountId),
    );
    return _readOpenAccountAddress(accountId);
  }

  Future<String?> _nativeMailboxAddress(
    int accountId, {
    String? requestedAddress,
  }) async {
    if (accountId <= DeltaAccountDefaults.legacyId) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    final transport = _transport;
    final generation = _credentialSession.generation;
    final cachedAddress = transport.selfJidForAccount(accountId);
    final raw = await transport.getCoreConfig(
      _deltaAccountAddressConfigKey,
      accountId: accountId,
    );
    final configuredAddress = normalizedAddressValue(
      validatedEmailAddress(raw),
    );
    if (generation != _credentialSession.generation ||
        !identical(transport, _transport)) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    if (raw == null || raw.trim().isEmpty) return null;
    if (configuredAddress == null || configuredAddress.isDeltaPlaceholderJid) {
      throw const EmailProvisioningMissingAddressException();
    }
    if (cachedAddress != null &&
        !cachedAddress.isDeltaPlaceholderJid &&
        !sameNormalizedAddressValue(cachedAddress, configuredAddress)) {
      if (requestedAddress != null &&
          requestedAddress != configuredAddress &&
          !sameNormalizedAddressValue(requestedAddress, cachedAddress)) {
        return null;
      }
      throw const EmailProvisioningAccountUnavailableException();
    }
    return configuredAddress;
  }

  Future<String> _readOpenAccountAddress(int accountId) async {
    final configuredAddress = await _nativeMailboxAddress(accountId);
    if (configuredAddress == null) {
      throw const EmailProvisioningMissingAddressException();
    }
    await _hydrateAccountAddress(
      address: configuredAddress,
      deltaAccountId: accountId,
    );
    return configuredAddress;
  }

  EmailOutgoingEncryptionMode _outgoingEncryptionModeForAccount(
    _EmailAccountBinding account,
  ) {
    return outgoingEncryptionModeForAddress(account.address);
  }

  Future<_EmailAccountBinding> _requireActiveEncryptionAccount() async {
    final scope = _activeCredentialScope;
    if (_activeAccount == null || scope == null) {
      throw const EmailEncryptionNoActiveAccountException();
    }
    return _accountBindingForScope(scope: scope);
  }

  Future<_EmailAccountBinding>
  _requireActiveEncryptionAccountForContactKey() async {
    try {
      return await _requireActiveEncryptionAccount();
    } on EmailEncryptionNoActiveAccountException {
      throw const EmailContactKeyNoActiveAccountException();
    }
  }

  Future<Directory> _createEmailEncryptionOperationDirectory() async {
    final root = await appOwnedTemporaryDirectory(
      emailEncryptionKeyTempDirectoryName,
    );
    await root.create(recursive: true);
    final operationName = normalizeAppOwnedPathSegment(
      'op-${DateTime.timestamp().microsecondsSinceEpoch}-${const Uuid().v4()}',
    );
    final directory = Directory(p.join(root.path, operationName));
    await directory.create();
    return directory;
  }

  Future<EmailOpenPgpKeyMetadata> _inspectOpenPgpKeyFile({
    required File file,
    required String expectedAddress,
    required DeltaOpenPgpKeyKind expectedKind,
  }) async {
    return _inspectOpenPgpArmoredKey(
      armored: await file.readAsString(),
      expectedAddress: expectedAddress,
      expectedKind: expectedKind,
    );
  }

  Future<EmailOpenPgpKeyMetadata> _inspectOpenPgpArmoredKey({
    required String armored,
    required String expectedAddress,
    required DeltaOpenPgpKeyKind expectedKind,
  }) async {
    final metadata = await _transport.inspectOpenPgpKey(
      armored: armored,
      expectedAddress: expectedAddress,
      expectedKind: expectedKind,
    );
    return EmailOpenPgpKeyMetadata(
      kind: switch (metadata.kind) {
        DeltaOpenPgpKeyKind.public => EmailOpenPgpKeyKind.public,
        DeltaOpenPgpKeyKind.private => EmailOpenPgpKeyKind.private,
      },
      fingerprint: metadata.fingerprint,
      userIds: metadata.userIds,
      hasExpectedAddress: metadata.hasExpectedAddress,
      hasEncryptionCapability: metadata.hasEncryptionCapability,
    );
  }

  Future<String> _readSingleArmoredPublicKey(File source) async {
    final sourceType = await FileSystemEntity.type(
      source.path,
      followLinks: false,
    );
    if (sourceType != FileSystemEntityType.file) {
      throw const EmailContactKeyUnsupportedFormatException();
    }
    final extension = p.extension(source.path).toLowerCase();
    if (!_emailEncryptionDirectImportExtensions.contains(extension)) {
      throw const EmailContactKeyUnsupportedFormatException();
    }
    final text = await source.readAsString();
    if (text.contains(_privateKeyArmorBegin)) {
      throw const EmailContactKeyUnsupportedFormatException();
    }
    final publicBlockCount = _armorMarkerCount(text, _publicKeyArmorBegin);
    if (publicBlockCount != 1) {
      throw const EmailContactKeyUnsupportedFormatException();
    }
    return text;
  }

  int _armorMarkerCount(String value, String marker) =>
      marker.isEmpty ? 0 : marker.allMatches(value).length;

  Future<File> _prepareEmailEncryptionImportFile({
    required File source,
    required Directory operationDirectory,
  }) async {
    final sourceType = await FileSystemEntity.type(
      source.path,
      followLinks: false,
    );
    if (sourceType != FileSystemEntityType.file) {
      throw const EmailEncryptionUnsupportedKeyFormatException();
    }
    final extension = p.extension(source.path).toLowerCase();
    if (extension == '.zip') {
      return _prepareEmailEncryptionImportFileFromZip(
        source: source,
        operationDirectory: operationDirectory,
      );
    }
    if (!_emailEncryptionDirectImportExtensions.contains(extension)) {
      throw const EmailEncryptionUnsupportedKeyFormatException();
    }
    final bytes = await source.readAsBytes();
    if (!_containsAsciiArmoredPrivateKey(bytes)) {
      throw const EmailEncryptionUnsupportedKeyFormatException();
    }
    final importFile = File(
      p.join(operationDirectory.path, _emailEncryptionImportFileName),
    );
    await importFile.writeAsBytes(bytes, flush: true);
    return importFile;
  }

  Future<File> _prepareEmailEncryptionImportFileFromZip({
    required File source,
    required Directory operationDirectory,
  }) async {
    final archive = ZipDecoder().decodeBytes(await source.readAsBytes());
    final candidates = <({ArchiveFile entry, Uint8List bytes})>[];
    for (final entry in archive.files) {
      final name = entry.name.trim();
      if (name.isEmpty ||
          p.isAbsolute(name) ||
          p.basename(name) != name ||
          p.normalize(name) != name ||
          entry.isSymbolicLink ||
          !entry.isFile) {
        throw const EmailEncryptionUnsupportedKeyFormatException();
      }
      final bytes = entry.readBytes();
      if (bytes != null && _containsAsciiArmoredPrivateKey(bytes)) {
        candidates.add((entry: entry, bytes: bytes));
      }
      entry.clear();
    }
    if (candidates.isEmpty) {
      throw const EmailEncryptionNoPrivateKeyFoundException();
    }
    final selected = _selectEmailEncryptionImportCandidate(candidates);
    final importFile = File(
      p.join(operationDirectory.path, _emailEncryptionImportFileName),
    );
    await importFile.writeAsBytes(selected.bytes, flush: true);
    return importFile;
  }

  ({ArchiveFile entry, Uint8List bytes}) _selectEmailEncryptionImportCandidate(
    List<({ArchiveFile entry, Uint8List bytes})> candidates,
  ) {
    if (candidates.length == 1) {
      return candidates.single;
    }
    final defaultNamePattern = RegExp(
      r'^private-key-.+-default-[0-9A-Fa-f]+\.asc$',
    );
    final defaultCandidates = candidates
        .where(
          (candidate) =>
              defaultNamePattern.hasMatch(p.basename(candidate.entry.name)),
        )
        .toList(growable: false);
    if (defaultCandidates.length == 1) {
      return defaultCandidates.single;
    }
    throw const EmailEncryptionAmbiguousKeyArchiveException();
  }

  bool _containsAsciiArmoredPrivateKey(List<int> bytes) =>
      _containsAsciiArmor(bytes, _privateKeyArmorBegin);

  bool _containsAsciiArmoredPublicKey(List<int> bytes) =>
      _containsAsciiArmor(bytes, _publicKeyArmorBegin);

  bool _containsAsciiArmor(List<int> bytes, String marker) {
    final int lastStart = bytes.length - marker.length;
    final int anchorOffset = marker.indexOf('B');
    var start = 0;
    while (start <= lastStart) {
      final int anchor = bytes.indexOf(
        marker.codeUnitAt(anchorOffset),
        start + anchorOffset,
      );
      if (anchor < 0) {
        return false;
      }
      start = anchor - anchorOffset;
      if (start > lastStart) {
        return false;
      }
      var offset = 0;
      while (offset < marker.length &&
          bytes[start + offset] == marker.codeUnitAt(offset)) {
        offset++;
      }
      if (offset == marker.length) {
        return true;
      }
      start++;
    }
    return false;
  }

  Future<void> _verifyEmailEncryptionKey(
    _EmailAccountBinding account, {
    required EmailEncryptionKeyException failure,
  }) async {
    final keyId = await _transport.getCoreConfig(
      _openPgpKeyIdConfigKey,
      accountId: account.deltaAccountId,
    );
    if (keyId == null || keyId.trim().isEmpty) {
      throw failure;
    }
  }

  Future<File> _zipEmailEncryptionExport({
    required Directory operationDirectory,
    required _EmailAccountBinding account,
  }) async {
    final ascFiles = <({String name, File file, Uint8List bytes})>[];
    await for (final entity in operationDirectory.list(followLinks: false)) {
      final entityPath = entity.path;
      final entityType = await FileSystemEntity.type(
        entityPath,
        followLinks: false,
      );
      if (entityType != FileSystemEntityType.file ||
          p.extension(entityPath).toLowerCase() != '.asc') {
        continue;
      }
      final file = File(entityPath);
      ascFiles.add((
        name: p.basename(file.path),
        file: file,
        bytes: await file.readAsBytes(),
      ));
    }
    ({String fingerprint, String name, Uint8List bytes})? privateKey;
    for (final candidate in ascFiles) {
      final privateFingerprint = _defaultEmailEncryptionExportKeyFingerprint(
        candidate.name,
        normalizedAddress: account.address,
        kind: EmailOpenPgpKeyKind.private,
      );
      if (privateFingerprint == null) {
        continue;
      }
      if (privateKey != null) {
        throw const EmailEncryptionExportFailedException();
      }
      if (!_containsAsciiArmoredPrivateKey(candidate.bytes)) {
        throw const EmailEncryptionExportFailedException();
      }
      final metadata = await _inspectOpenPgpKeyFile(
        file: candidate.file,
        expectedAddress: account.address,
        expectedKind: DeltaOpenPgpKeyKind.private,
      );
      if (!metadata.hasEncryptionCapability ||
          metadata.fingerprint.toLowerCase() !=
              privateFingerprint.toLowerCase()) {
        throw const EmailEncryptionExportFailedException();
      }
      privateKey = (
        fingerprint: privateFingerprint,
        name: candidate.name,
        bytes: candidate.bytes,
      );
    }
    final privateKeyValue = privateKey;
    if (privateKeyValue == null) {
      throw const EmailEncryptionExportFailedException();
    }
    ({String name, Uint8List bytes})? publicKey;
    for (final candidate in ascFiles) {
      final publicFingerprint = _defaultEmailEncryptionExportKeyFingerprint(
        candidate.name,
        normalizedAddress: account.address,
        kind: EmailOpenPgpKeyKind.public,
      );
      if (publicFingerprint == null ||
          publicFingerprint.toLowerCase() !=
              privateKeyValue.fingerprint.toLowerCase()) {
        continue;
      }
      if (publicKey != null) {
        throw const EmailEncryptionExportFailedException();
      }
      if (!_containsAsciiArmoredPublicKey(candidate.bytes)) {
        throw const EmailEncryptionExportFailedException();
      }
      final metadata = await _inspectOpenPgpKeyFile(
        file: candidate.file,
        expectedAddress: account.address,
        expectedKind: DeltaOpenPgpKeyKind.public,
      );
      if (!metadata.hasEncryptionCapability ||
          metadata.fingerprint.toLowerCase() !=
              privateKeyValue.fingerprint.toLowerCase()) {
        throw const EmailEncryptionExportFailedException();
      }
      publicKey = (name: candidate.name, bytes: candidate.bytes);
    }
    final archive = Archive()
      ..addFile(ArchiveFile.bytes(privateKeyValue.name, privateKeyValue.bytes));
    final publicKeyValue = publicKey;
    if (publicKeyValue != null) {
      archive.addFile(
        ArchiveFile.bytes(publicKeyValue.name, publicKeyValue.bytes),
      );
    }
    final archiveBytes = ZipEncoder().encode(archive);
    _validateEmailEncryptionExportArchiveBytes(
      archiveBytes,
      normalizedAddress: account.address,
      failure: const EmailEncryptionExportFailedException(),
    );
    final archivePath = p.join(
      operationDirectory.path,
      _emailEncryptionExportArchiveName,
    );
    final archiveFile = File(archivePath);
    await archiveFile.writeAsBytes(archiveBytes, flush: true);
    if (!await archiveFile.exists()) {
      throw const EmailEncryptionExportFailedException();
    }
    _validateEmailEncryptionExportArchiveBytes(
      await archiveFile.readAsBytes(),
      normalizedAddress: account.address,
      failure: const EmailEncryptionExportFailedException(),
    );
    return archiveFile;
  }

  String? _defaultEmailEncryptionExportKeyFingerprint(
    String basename, {
    required String normalizedAddress,
    required EmailOpenPgpKeyKind kind,
  }) {
    final prefix = switch (kind) {
      EmailOpenPgpKeyKind.public => 'public',
      EmailOpenPgpKeyKind.private => 'private',
    };
    final match = RegExp(
      '^$prefix-key-${RegExp.escape(normalizedAddress)}-default-'
      r'([0-9A-Fa-f]+)\.asc$',
    ).firstMatch(basename);
    return match?.group(1);
  }

  void _validateEmailEncryptionExportArchiveBytes(
    List<int> bytes, {
    required String normalizedAddress,
    required EmailEncryptionKeyException failure,
  }) {
    if (bytes.isEmpty) {
      throw failure;
    }
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      String? privateFingerprint;
      final publicFingerprints = <String>[];
      for (final entry in archive.files) {
        final name = entry.name.trim();
        if (name.isEmpty ||
            p.isAbsolute(name) ||
            p.basename(name) != name ||
            p.normalize(name) != name ||
            entry.isSymbolicLink ||
            !entry.isFile) {
          throw failure;
        }
        final privateEntryFingerprint =
            _defaultEmailEncryptionExportKeyFingerprint(
              name,
              normalizedAddress: normalizedAddress,
              kind: EmailOpenPgpKeyKind.private,
            );
        if (privateEntryFingerprint != null) {
          final entryBytes = entry.readBytes();
          if (entryBytes == null ||
              !_containsAsciiArmoredPrivateKey(entryBytes)) {
            throw failure;
          }
          if (privateFingerprint != null) {
            throw failure;
          }
          privateFingerprint = privateEntryFingerprint;
          continue;
        }
        final publicEntryFingerprint =
            _defaultEmailEncryptionExportKeyFingerprint(
              name,
              normalizedAddress: normalizedAddress,
              kind: EmailOpenPgpKeyKind.public,
            );
        if (publicEntryFingerprint == null) {
          throw failure;
        }
        final entryBytes = entry.readBytes();
        if (entryBytes == null || !_containsAsciiArmoredPublicKey(entryBytes)) {
          throw failure;
        }
        publicFingerprints.add(publicEntryFingerprint);
      }
      final privateFingerprintValue = privateFingerprint;
      if (privateFingerprintValue == null) {
        throw failure;
      }
      for (final fingerprint in publicFingerprints) {
        if (fingerprint.toLowerCase() !=
            privateFingerprintValue.toLowerCase()) {
          throw failure;
        }
      }
      if (publicFingerprints.length > 1) {
        throw failure;
      }
    } on FormatException {
      throw failure;
    }
  }

  Future<void> _cleanupEmailEncryptionOperationDirectory(
    Directory directory,
  ) async {
    try {
      await cleanupEmailEncryptionTempPath(directory.path);
    } on FileSystemException catch (error, stackTrace) {
      _log.warning(
        'Failed to clean email encryption key temp directory.',
        error,
        stackTrace,
      );
    }
  }

  Future<void> _applyOpenPgpBaseConfigForAccount(
    _EmailAccountBinding account,
  ) async {
    final supported = await _transport.setCoreConfigIfSupported(
      key: _signUnencryptedConfigKey,
      value: _signUnencryptedDisabledValue,
      accountId: account.deltaAccountId,
    );
    if (!supported) {
      _log.fine(
        'Delta config $_signUnencryptedConfigKey unsupported for '
        'accountId=${account.deltaAccountId} address=${account.address}.',
      );
    }
  }

  Future<void> _prepareAccountConfiguration(
    _EmailAccountBinding account,
  ) async {
    await _requireDeltaDownloadLimit(accountIds: [account.deltaAccountId]);
    await _disableExistingHistoryImport(account.deltaAccountId);
    await _applyOpenPgpBaseConfigForAccount(account);
  }

  Future<void> _ensureAccountConfigured({
    required String scope,
    required _EmailAccountBinding account,
    bool forceProvisioning = false,
  }) async {
    final generation = _credentialSession.generation;
    await _transport.ensureAccountSession(account.deltaAccountId);
    final configured = await _transport.isConfigured(
      accountId: account.deltaAccountId,
    );
    if (configured && !forceProvisioning) {
      return;
    }
    final principalAccount = await _accountBindingForScope(scope: scope);
    if (principalAccount.deltaAccountId != account.deltaAccountId ||
        !sameNormalizedAddressValue(
          principalAccount.address,
          account.address,
        )) {
      throw const EmailProvisioningConfigurationException();
    }
    final EmailAccount? credentials = await _accountForScope(scope);
    if (credentials == null || credentials.password.isEmpty) {
      throw const EmailProvisioningMissingPasswordException();
    }
    final Map<String, String> configureOverrides =
        _buildConfigureAccountOverrides(
          address: account.address,
          password: credentials.password,
        );
    try {
      await _prepareAccountConfiguration(account);
      await _transport.configureAccount(
        address: account.address,
        password: credentials.password,
        additional: configureOverrides,
        accountId: account.deltaAccountId,
      );
    } on DeltaSafeException catch (error, stackTrace) {
      if (generation != _credentialSession.generation) {
        throw const EmailServiceStoppingException();
      }
      final mapped = DeltaChatExceptionMapper.fromDeltaSafe(
        error,
        operation: 'configure email account',
      );
      final errorType = error.runtimeType;
      _log.warning(
        'Failed to configure email account ($errorType).',
        null,
        stackTrace,
      );
      if (mapped.code == DeltaChatErrorCode.network ||
          mapped.code == DeltaChatErrorCode.server) {
        throw const EmailProvisioningNetworkUnavailableException();
      }
      final isAuthFailure = mapped is DeltaAuthException;
      throw isAuthFailure
          ? const EmailProvisioningAuthenticationFailedException()
          : const EmailProvisioningConfigurationException();
    }
  }

  Future<int> _ensureDeltaChatIdForAccount({
    required Chat chat,
    required _EmailAccountBinding account,
  }) async {
    final chatId = await _deltaChatIdForAccount(
      chat: chat,
      deltaAccountId: account.deltaAccountId,
      createIfMissing: true,
    );
    if (chatId == null) {
      throw const EmailServiceMissingRecipientMetadataException();
    }
    return chatId;
  }

  Future<int?> _deltaChatIdForAccount({
    required Chat chat,
    required int deltaAccountId,
    bool createIfMissing = false,
  }) async {
    if (_blocksRuntimeReentry) {
      if (createIfMissing) {
        throw const EmailServiceStoppingException();
      }
      return null;
    }
    final Chat resolvedChat = await _trackAppDatabaseOperation(
      () => _storedEmailOutboundChat(chatId: chat.chatId),
    );
    if (_blocksRuntimeReentry) {
      if (createIfMissing) {
        throw const EmailServiceStoppingException();
      }
      return null;
    }
    final accountJid = normalizedAddressValue(resolvedChat.accountJid);
    final peerJid = normalizedAddressValue(resolvedChat.peerJid);
    if (accountJid == null || peerJid == null) {
      throw const EmailServiceMissingRecipientMetadataException();
    }
    final accountAddress = await _validatedDeltaAccountAddress(deltaAccountId);
    if (!sameNormalizedAddressValue(accountJid, accountAddress)) {
      throw const EmailProvisioningAccountUnavailableException();
    }
    final existingDeltaChatIds = await _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      return db.getDeltaChatIdsForAccount(
        chatId: resolvedChat.chatId,
        deltaAccountId: deltaAccountId,
      );
    });
    if (_blocksRuntimeReentry) {
      if (createIfMissing) {
        throw const EmailServiceStoppingException();
      }
      return null;
    }
    final activeDeltaChatId = resolvedChat.deltaChatId;
    if (!createIfMissing) {
      if (activeDeltaChatId != null &&
          existingDeltaChatIds.contains(activeDeltaChatId)) {
        return activeDeltaChatId;
      }
      return existingDeltaChatIds.length == 1
          ? existingDeltaChatIds.single
          : null;
    }
    final trustedKey = await _trustedContactKeyForNewSend(
      recipientAddress: peerJid,
      deltaAccountId: deltaAccountId,
    );
    if (trustedKey != null) {
      final remote = await _encryptedSendableDeltaChat(
        chatId: trustedKey.deltaChatId,
        deltaAccountId: deltaAccountId,
      );
      if (!_deltaDirectChatMatches(remote, trustedKey.deltaChatId, peerJid)) {
        throw const EmailServiceTrustedContactKeyUnavailableException();
      }
      await _trackAppDatabaseOperation(() async {
        final db = await _databaseBuilder();
        await db.upsertEmailChatAccount(
          chatId: resolvedChat.chatId,
          deltaAccountId: deltaAccountId,
          deltaChatId: trustedKey.deltaChatId,
        );
      });
      return trustedKey.deltaChatId;
    }
    int? excludedGroup;
    if (activeDeltaChatId != null &&
        existingDeltaChatIds.contains(activeDeltaChatId) &&
        _outgoingEncryptionModeForAccount(
              _EmailAccountBinding(
                address: accountAddress,
                deltaAccountId: deltaAccountId,
              ),
            ) ==
            EmailOutgoingEncryptionMode.autocryptBeta) {
      final remote = await _encryptedSendableDeltaChat(
        chatId: activeDeltaChatId,
        deltaAccountId: deltaAccountId,
      );
      if (remote != null) {
        if (_deltaDirectChatMatches(remote, activeDeltaChatId, peerJid)) {
          return activeDeltaChatId;
        }
        if (remote.type != DeltaChatType.group) {
          throw const EmailServiceMissingRecipientMetadataException();
        }
        excludedGroup = remote.id;
      }
    }
    final ensuredDeltaChatId = await _guardDeltaOperation(
      operation: 'ensure email chat',
      body: () => _transport.ensureChatForAddress(
        address: peerJid,
        displayName: resolvedChat.contactDisplayName ?? resolvedChat.title,
        accountId: deltaAccountId,
      ),
    );
    if (ensuredDeltaChatId == excludedGroup) {
      throw const EmailServiceMissingRecipientMetadataException();
    }
    if (_blocksRuntimeReentry) {
      throw const EmailServiceStoppingException();
    }
    await _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      await db.upsertEmailChatAccount(
        chatId: resolvedChat.chatId,
        deltaAccountId: deltaAccountId,
        deltaChatId: ensuredDeltaChatId,
      );
      await _updateActiveChatDeltaReference(
        chat: resolvedChat,
        deltaAccountId: deltaAccountId,
        deltaChatId: ensuredDeltaChatId,
        emailAddress: peerJid,
      );
    });
    return ensuredDeltaChatId;
  }

  Future<List<int>> _storedDeltaChatIdsForReadState({
    required Chat chat,
    required int deltaAccountId,
  }) async {
    final Chat resolvedChat = await _trackAppDatabaseOperation(
      () => _storedDirectChat(chatId: chat.chatId),
    );
    final mappedDeltaChatIds = await _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      return db.getDeltaChatIdsForAccount(
        chatId: resolvedChat.chatId,
        deltaAccountId: deltaAccountId,
      );
    });
    final messageDeltaChatIds = await _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      return db.getMessageDeltaChatIdsForAccount(
        chatId: resolvedChat.chatId,
        deltaAccountId: deltaAccountId,
      );
    });
    final ordered = <int>{...mappedDeltaChatIds, ...messageDeltaChatIds};
    final directChatIds = <int>[];
    for (final chatId in ordered) {
      final remote = await _transport.getChat(
        chatId,
        accountId: deltaAccountId,
      );
      if (_deltaDirectChatMatches(remote, chatId, resolvedChat.peerJid) &&
          !await (await _databaseBuilder()).nativeChatHasOtherConversations(
            deltaAccountId,
            chatId,
            resolvedChat.chatId,
          )) {
        directChatIds.add(chatId);
      }
    }
    return directChatIds;
  }

  bool _deltaDirectChatMatches(
    DeltaChat? remote,
    int chatId,
    String? peerAddress,
  ) =>
      remote != null &&
      remote.id == chatId &&
      remote.type == DeltaChatType.single &&
      peerAddress != null &&
      sameNormalizedAddressValue(remote.contactAddress, peerAddress);

  Future<DeltaChat?> _encryptedSendableDeltaChat({
    required int chatId,
    required int deltaAccountId,
  }) async {
    final capabilities = await _transport.chatSendCapabilities(
      chatId: chatId,
      accountId: deltaAccountId,
    );
    if (!capabilities.isEncryptedAndSendable) return null;
    final remote = await _transport.getChat(chatId, accountId: deltaAccountId);
    if (remote == null || remote.id != chatId) {
      throw const EmailServiceMissingRecipientMetadataException();
    }
    return remote;
  }

  Future<EmailTrustedContactKey?> _trustedContactKeyForNewSend({
    required String recipientAddress,
    required int deltaAccountId,
  }) async {
    final accountAddress = normalizedAddressValue(
      _transport.selfJidForAccount(deltaAccountId),
    );
    if (accountAddress == null ||
        outgoingEncryptionModeForAddress(accountAddress) !=
            EmailOutgoingEncryptionMode.autocryptBeta) {
      return null;
    }
    final normalizedRecipient = normalizedAddressValue(recipientAddress);
    if (normalizedRecipient == null || normalizedRecipient.isEmpty) {
      return null;
    }
    final data = await _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      return db.getEmailTrustedContactKey(
        deltaAccountId: deltaAccountId,
        address: normalizedRecipient,
      );
    });
    return data == null ? null : EmailTrustedContactKey.fromData(data);
  }

  Future<_EmailChatBinding> _bindEmailChat(String chatId) async {
    await _ensureReady();
    final String scope = _requireActiveScope();
    final Chat resolvedChat = await _trackAppDatabaseOperation(
      () => _storedEmailOutboundChat(chatId: chatId),
    );
    final _EmailAccountBinding account = await _accountBindingForChat(
      resolvedChat,
    );
    if (_blocksRuntimeReentry) {
      throw const EmailServiceStoppingException();
    }
    await _ensureAccountConfigured(scope: scope, account: account);
    final int deltaChatId = await _ensureDeltaChatIdForAccount(
      chat: resolvedChat,
      account: account,
    );
    return _EmailChatBinding(
      chat: resolvedChat,
      deltaChatId: deltaChatId,
      account: account,
    );
  }

  Future<bool> _clearCredentials(String scope) async {
    var succeeded = true;
    if (!await _credentialStore.delete(key: _addressKeyForScope(scope))) {
      succeeded = false;
    }
    if (!await _credentialStore.delete(key: _passwordKeyForScope(scope))) {
      succeeded = false;
    }
    if (!await _credentialStore.delete(key: _provisionedKeyForScope(scope))) {
      succeeded = false;
    }
    if (!await _credentialStore.delete(
      key: _connectionOverrideKeyForScope(scope),
    )) {
      succeeded = false;
    }
    _credentialSession.clearScope(
      scope,
      preserveActiveSession: false,
      clearEphemeralState: true,
    );
    return succeeded;
  }

  Future<T> _guardDeltaOperation<T>({
    required String operation,
    required Future<T> Function() body,
  }) async {
    if (_nativeCleanupPending) {
      throw const EmailServiceStoppingException();
    }
    try {
      return await body();
    } on DeltaSafeException catch (error) {
      throw DeltaChatExceptionMapper.fromDeltaSafe(error, operation: operation);
    }
  }

  Future<bool> _storePendingPassword(
    _EmailCredentialScopeState mailbox,
    String password,
  ) async {
    mailbox.hasEphemeralConnectionOverride = false;
    mailbox.isEphemerallyProvisioned = false;
    if (!await _credentialStore.delete(key: mailbox.connectionOverrideKey)) {
      return false;
    }
    return _credentialStore.write(key: mailbox.passwordKey, value: password);
  }

  Future<bool> persistSessionCredentials({required String jid}) async {
    final String scope = _scopeForJid(jid);
    final credentials = sessionCredentials;
    if (credentials == null ||
        credentials.password.isEmpty ||
        _scopeForJid(credentials.address) != scope) {
      return false;
    }
    final mailbox = _credentialSession.scopeState(scope);
    final configured =
        _activeCredentialScope == scope &&
        mailbox.isEphemerallyProvisioned &&
        mailbox.activeAccount?.password == credentials.password;
    final addressSaved = await _credentialStore.write(
      key: mailbox.addressKey,
      value: credentials.address,
    );
    if (!addressSaved) return false;
    if (configured) {
      final saved = await _credentialStore.write(
        key: mailbox.passwordKey,
        value: credentials.password,
      );
      if (!saved) return false;
    } else if (await _credentialStore.read(key: mailbox.passwordKey) !=
        credentials.password) {
      if (!await _storePendingPassword(mailbox, credentials.password)) {
        return false;
      }
    }
    final [
      storedAddress,
      storedPassword,
    ] = await Future.wait<CredentialReadResult>([
      _credentialStore.readResult(key: mailbox.addressKey),
      _credentialStore.readResult(key: mailbox.passwordKey),
    ]);
    if (storedAddress is! CredentialReadValue ||
        storedAddress.value != credentials.address ||
        storedPassword is! CredentialReadValue ||
        storedPassword.value != credentials.password) {
      return false;
    }

    if (!configured) return true;
    if (mailbox.hasEphemeralConnectionOverride &&
        !await _credentialStore.write(
          key: mailbox.connectionOverrideKey,
          value: _credentialTrueValue,
        )) {
      return false;
    }
    return _credentialStore.write(
      key: mailbox.provisionedKey,
      value: _credentialTrueValue,
    );
  }

  Future<bool> clearStoredCredentials({
    required String jid,
    bool preserveActiveSession = false,
  }) async {
    final scope = _scopeForJid(jid);
    final keys = <RegisteredCredentialKey>[
      _addressKeyForScope(scope),
      _passwordKeyForScope(scope),
      _provisionedKeyForScope(scope),
      _connectionOverrideKeyForScope(scope),
    ];
    var succeeded = true;
    for (final key in keys) {
      if (!await _credentialStore.delete(key: key)) {
        succeeded = false;
      }
    }
    if (!preserveActiveSession ||
        (_activeCredentialScope == scope && _activeAccount != null)) {
      _clearProvisioningRuntimeFailure(scope);
    }
    _credentialSession.clearScope(
      scope,
      preserveActiveSession: preserveActiveSession,
      clearEphemeralState: !preserveActiveSession,
    );
    final storedValues = await Future.wait<CredentialReadResult>([
      for (final key in keys) _credentialStore.readResult(key: key),
    ]);
    return succeeded &&
        storedValues.every((value) => value is CredentialReadAbsent);
  }

  Future<EmailChatNoticeSyncResult> syncChatNoticeState(
    String chatId, {
    bool Function()? canMarkNoticed,
  }) {
    final credentialScope = _requireActiveScope();
    final key = (
      credentialScope: credentialScope,
      chatId: chatId,
      canMarkNoticed: canMarkNoticed,
    );
    final inFlight = _noticeSyncInFlight[key];
    if (inFlight != null) {
      return inFlight;
    }
    final task = _syncChatNoticeState(
      chatId,
      credentialScope: credentialScope,
      canMarkNoticed: canMarkNoticed,
    );
    _noticeSyncInFlight[key] = task;
    return task.whenComplete(() {
      if (identical(_noticeSyncInFlight[key], task)) {
        _noticeSyncInFlight.remove(key);
      }
    });
  }

  Future<EmailChatNoticeSyncResult> _syncChatNoticeState(
    String chatId, {
    required String credentialScope,
    required bool Function()? canMarkNoticed,
  }) async {
    try {
      var syncResult = const EmailChatNoticeSyncResult(
        status: EmailChatNoticeSyncStatus.unresolved,
      );
      await _readStateQueue.run(() async {
        if (canMarkNoticed?.call() == false) return;
        await _ensureReady();
        if (_blocksRuntimeReentry ||
            _activeCredentialScope != credentialScope) {
          syncResult = const EmailChatNoticeSyncResult(
            status: EmailChatNoticeSyncStatus.failed,
          );
          return;
        }
        final Chat resolvedChat = await _trackAppDatabaseOperation(
          () => _storedDirectChat(chatId: chatId),
        );
        final account = await _accountBindingForChat(resolvedChat);
        if (_blocksRuntimeReentry ||
            _activeCredentialScope != credentialScope) {
          syncResult = const EmailChatNoticeSyncResult(
            status: EmailChatNoticeSyncStatus.failed,
          );
          return;
        }
        final chatIds = await _storedDeltaChatIdsForReadState(
          chat: resolvedChat,
          deltaAccountId: account.deltaAccountId,
        );
        var requestedNoticeCount = 0;
        var acceptedNoticeCount = 0;
        for (final chatId in chatIds) {
          if (_blocksRuntimeReentry ||
              _activeCredentialScope != credentialScope ||
              canMarkNoticed?.call() == false) {
            break;
          }
          requestedNoticeCount += 1;
          final result = await _transport.markNoticedChat(
            chatId,
            accountId: account.deltaAccountId,
          );
          if (result) {
            acceptedNoticeCount += 1;
          }
        }
        final status = requestedNoticeCount == 0
            ? EmailChatNoticeSyncStatus.unresolved
            : acceptedNoticeCount == chatIds.length
            ? EmailChatNoticeSyncStatus.freshCleared
            : acceptedNoticeCount > 0
            ? EmailChatNoticeSyncStatus.partial
            : EmailChatNoticeSyncStatus.failed;
        syncResult = EmailChatNoticeSyncResult(
          status: status,
          deltaAccountId: account.deltaAccountId,
          chatIds: chatIds,
          noticeRequestCount: requestedNoticeCount,
          noticeAcceptedCount: acceptedNoticeCount,
          coreNoticeRequested: requestedNoticeCount > 0,
          coreNoticeAccepted: acceptedNoticeCount > 0,
        );
      });
      return syncResult;
    } on EmailProvisioningException catch (error, stackTrace) {
      _log.fine('Email noticed sync failed.', error, stackTrace);
      return const EmailChatNoticeSyncResult(
        status: EmailChatNoticeSyncStatus.failed,
      );
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      _log.fine('Email noticed sync failed.', error, stackTrace);
      return const EmailChatNoticeSyncResult(
        status: EmailChatNoticeSyncStatus.failed,
      );
    } on DeltaSafeException catch (error, stackTrace) {
      _log.fine('Email noticed sync failed.', error, stackTrace);
      return const EmailChatNoticeSyncResult(
        status: EmailChatNoticeSyncStatus.failed,
      );
    }
  }

  Future<bool> markSeenMessages(
    List<Message> messages, {
    required bool sendReadReceipts,
    String? chatJidScope,
  }) async => (await syncSeenMessages(
    messages,
    sendReadReceipts: sendReadReceipts,
    chatJidScope: chatJidScope,
  )).terminalSuccess;

  Future<EmailMessageSeenSyncResult> syncSeenMessages(
    List<Message> messages, {
    required bool sendReadReceipts,
    String? chatJidScope,
  }) async {
    try {
      final credentialScope = _activeCredentialScope;
      var syncResult = const EmailMessageSeenSyncResult(
        status: EmailMessageSeenSyncStatus.unresolved,
      );
      await _readStateQueue.run(() async {
        if (_activeCredentialScope != credentialScope) return;
        await _ensureReady();
        await _mdnConfigQueue.run(() async {
          if (_activeCredentialScope != credentialScope ||
              _nativeCleanupPending ||
              _blocksRuntimeReentry ||
              (!kEnableDemoChats && !_acceptsRuntimeWork)) {
            syncResult = const EmailMessageSeenSyncResult(
              status: EmailMessageSeenSyncStatus.failed,
            );
            return;
          }
          final idsByAccount = await _trackAppDatabaseOperation(() async {
            final db = await _databaseBuilder();
            return _deltaSeenDebtTargetsForMessages(
              db: db,
              messages: messages,
              chatJidScope: chatJidScope,
            );
          });
          final submittedCount = idsByAccount.values.fold<int>(
            0,
            (sum, ids) => sum + ids.length,
          );
          if (submittedCount == 0) {
            syncResult = const EmailMessageSeenSyncResult(
              status: EmailMessageSeenSyncStatus.sent,
            );
            return;
          }
          var transportAcceptedCount = 0;
          try {
            for (final entry in idsByAccount.entries) {
              final receiptGroups = await _trackAppDatabaseOperation(() async {
                final db = await _databaseBuilder();
                final storedMessages = await db.getMessagesByDeltaIds(
                  entry.value,
                  deltaAccountId: entry.key,
                );
                final groups = <bool, List<int>>{};
                for (final message in storedMessages) {
                  if (message.deltaAccountId != entry.key ||
                      message.deltaMsgId == null) {
                    continue;
                  }
                  var chat = await db.getChat(message.chatId);
                  final applySettings = _applyStoredChatSettings;
                  if (applySettings != null) chat = await applySettings(chat);
                  if (chat == null ||
                      !sameNormalizedAddressValue(
                        chat.accountJid,
                        _selfSenderJidForAccount(entry.key),
                      )) {
                    continue;
                  }
                  final enabled =
                      sendReadReceipts &&
                      !chat.isMessageRequest &&
                      !chat.spam &&
                      !message.providerSpam;
                  groups
                      .putIfAbsent(enabled, () => <int>[])
                      .add(message.deltaMsgId!);
                }
                return groups;
              });
              for (final group in receiptGroups.entries) {
                final configuredAccountIds =
                    await _applyEmailReadReceiptPreference(
                      accountIds: [entry.key],
                      enabled: group.key,
                    );
                if (!configuredAccountIds.contains(entry.key)) continue;
                final result = await _transport.markSeenMessages(
                  group.value,
                  accountId: entry.key,
                );
                if (!result) continue;
                transportAcceptedCount += group.value.length;
                await _trackAppDatabaseOperation(() async {
                  final db = await _databaseBuilder();
                  await db.markDeltaMessagesSeenSynced(
                    deltaAccountId: entry.key,
                    deltaMsgIds: group.value,
                  );
                });
              }
            }
          } finally {
            await _applyEmailReadReceiptPreference(
              accountIds: idsByAccount.keys.toList(growable: false),
              enabled: _emailReadReceiptsEnabled,
            );
          }
          syncResult = EmailMessageSeenSyncResult(
            status: transportAcceptedCount == submittedCount
                ? EmailMessageSeenSyncStatus.sent
                : EmailMessageSeenSyncStatus.pending,
            submittedCount: submittedCount,
            verifiedSeenCount: transportAcceptedCount,
            unresolvedCount: submittedCount - transportAcceptedCount,
            transportAcceptedCount: transportAcceptedCount,
          );
        });
      });
      return syncResult;
    } on DeltaChatException catch (error, stackTrace) {
      _log.fine('Email unread sync failed.', error, stackTrace);
      return const EmailMessageSeenSyncResult(
        status: EmailMessageSeenSyncStatus.failed,
      );
    } on EmailProvisioningException catch (error, stackTrace) {
      _log.fine('Email unread sync failed.', error, stackTrace);
      return const EmailMessageSeenSyncResult(
        status: EmailMessageSeenSyncStatus.failed,
      );
    } on EmailServiceStoppingException catch (error, stackTrace) {
      _log.fine('Email unread sync failed.', error, stackTrace);
      return const EmailMessageSeenSyncResult(
        status: EmailMessageSeenSyncStatus.failed,
      );
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      _log.fine('Email unread sync failed.', error, stackTrace);
      return const EmailMessageSeenSyncResult(
        status: EmailMessageSeenSyncStatus.failed,
      );
    } on DeltaSafeException catch (error, stackTrace) {
      _log.fine('Email unread sync failed.', error, stackTrace);
      return const EmailMessageSeenSyncResult(
        status: EmailMessageSeenSyncStatus.failed,
      );
    } on StateError catch (error, stackTrace) {
      _log.fine('Email unread sync failed.', error, stackTrace);
      return const EmailMessageSeenSyncResult(
        status: EmailMessageSeenSyncStatus.failed,
      );
    }
  }

  String? _emailSelfJidForReadRepair({
    required int accountId,
    required Chat? chat,
  }) {
    final transportAccountJid = normalizedAddressValue(
      _transport.selfJidForAccount(accountId),
    );
    if (transportAccountJid == null) {
      return null;
    }
    final owningChat = chat;
    if (owningChat == null) {
      return null;
    }
    final chatAccountJid = normalizedAddressValue(owningChat.accountJid);
    if (chatAccountJid == null ||
        !sameNormalizedAddressValue(chatAccountJid, transportAccountJid)) {
      return null;
    }
    return transportAccountJid;
  }

  Future<List<Message>> _seenMessageCandidatesForMessages({
    required XmppDatabase db,
    required List<Message> messages,
  }) async {
    final candidates = <({int accountId, int messageId}), Message>{};
    for (final message in messages) {
      final messageCandidates = await _messageCandidatesForRfcGroup(
        db: db,
        message: message,
      );
      for (final candidate in message.selectedEmailParts(messageCandidates)) {
        if (candidate.chatId != message.chatId) {
          continue;
        }
        final deltaId = candidate.deltaMsgId;
        final deltaAccountId = candidate.deltaAccountId;
        if (deltaId == null || deltaAccountId == null) {
          continue;
        }
        candidates[(accountId: deltaAccountId, messageId: deltaId)] = candidate;
      }
    }
    return candidates.values.toList(growable: false);
  }

  Future<Map<int, List<int>>> _deltaSeenDebtTargetsForMessages({
    required XmppDatabase db,
    required List<Message> messages,
    String? chatJidScope,
  }) async {
    final activeAccountIds = _usableDeltaAccountIds(
      await _transport.accountIds(),
    );
    if (activeAccountIds.isEmpty) {
      return const <int, List<int>>{};
    }
    final visibleCandidates = await _seenMessageCandidatesForMessages(
      db: db,
      messages: messages,
    );
    final scopedChatJids = <String>{
      for (final message in messages) message.chatId.trim(),
      ?chatJidScope?.trim(),
    }..removeWhere((jid) => jid.isEmpty);
    const pendingDebtLimit = 500;
    final storedDebtCandidates = scopedChatJids.isEmpty
        ? const <Message>[]
        : await db.getDisplayedEmailMessagesPendingDeltaSeen(
            chatJids: scopedChatJids,
            limit: pendingDebtLimit,
          );
    final candidatesByLocator = <({int accountId, int messageId}), Message>{};
    for (final message in visibleCandidates) {
      _putDeltaSeenDebtCandidate(candidatesByLocator, message);
    }
    for (final message in storedDebtCandidates) {
      _putDeltaSeenDebtCandidate(candidatesByLocator, message);
    }
    if (candidatesByLocator.isEmpty) {
      return const <int, List<int>>{};
    }
    final idsByAccount = <int, LinkedHashSet<int>>{};
    final owners = <String, Chat?>{};
    for (final message in candidatesByLocator.values) {
      if (message.deltaSeenSynced) {
        continue;
      }
      final deltaId = message.deltaMsgId;
      if (deltaId == null || deltaId <= _deltaEventMessageUnset) {
        continue;
      }
      final accountId = await _validatedActiveDeltaAccountIdForStoredMessage(
        message,
        activeAccountIds: activeAccountIds,
      );
      if (accountId == null) {
        continue;
      }
      if (!owners.containsKey(message.chatId)) {
        owners[message.chatId] = await db.getChat(message.chatId);
      }
      final emailSelfJid = _emailSelfJidForReadRepair(
        accountId: accountId,
        chat: owners[message.chatId],
      );
      if (emailSelfJid == null || message.isFromAccount(emailSelfJid)) {
        continue;
      }
      idsByAccount.putIfAbsent(accountId, LinkedHashSet<int>.new).add(deltaId);
    }
    return {
      for (final entry in idsByAccount.entries)
        if (entry.value.isNotEmpty)
          entry.key: List<int>.unmodifiable(entry.value),
    };
  }

  void _putDeltaSeenDebtCandidate(
    Map<({int accountId, int messageId}), Message> candidatesByLocator,
    Message message,
  ) {
    final deltaId = message.deltaMsgId;
    final deltaAccountId = message.deltaAccountId;
    if (deltaId == null ||
        deltaId <= _deltaEventMessageUnset ||
        deltaAccountId == null) {
      return;
    }
    if (!message.displayed) {
      return;
    }
    if (message.deltaSeenSynced) {
      return;
    }
    candidatesByLocator[(accountId: deltaAccountId, messageId: deltaId)] =
        message;
  }

  Future<List<Message>> _messageCandidatesForRfcGroup({
    required XmppDatabase db,
    required Message message,
  }) async {
    final originId = message.originID?.trim();
    if (originId == null ||
        originId.isEmpty ||
        message.emailRfcGroupKey == null) {
      return [message];
    }
    final siblings = await db.getEmailMessagesByRfcGroup(
      chatId: message.chatId,
      originID: originId,
    );
    return siblings.where(message.hasSameEmailRfcGroup).toList(growable: false);
  }

  Stream<bool> watchMailboxDeletion(Message message) {
    return readyTransitionStream
        .startWith(null)
        .switchMap(
          (_) => events
              .where(
                (event) =>
                    event.accountId == message.deltaAccountId &&
                    (event.type == DeltaEventCode.imapInboxIdle ||
                        event.type == DeltaEventCode.msgsChanged &&
                            (event.data1 == 0 ||
                                event.data1 == message.deltaChatId)),
              )
              .map<void>((_) {})
              .startWith(null),
        )
        .asyncMapBuffer(
          (_) => _withEmailDeletionSelection([message], (
            db,
            selected,
            localFailures,
          ) async {
            if (selected.length != 1 || localFailures.isNotEmpty) return false;
            final account = selected.entries.single;
            return _transport.canDeleteMessages(
              account.value.keys.toList(),
              accountId: account.key,
            );
          }),
        )
        .distinct();
  }

  Future<bool> deleteMessages(List<Message> messages) =>
      _withEmailDeletionSelection(messages, (
        db,
        selected,
        localFailures,
      ) async {
        for (final account in selected.entries) {
          if (!await _transport.deleteMessages(
            account.value.keys.toList(),
            accountId: account.key,
          )) {
            return false;
          }
          final idsByChat = <String, List<String>>{};
          for (final message in account.value.values) {
            idsByChat
                .putIfAbsent(message.chatId, () => [])
                .add(message.stanzaID);
          }
          for (final entry in idsByChat.entries) {
            await db.deleteMessagesByStanzaIds(entry.value, chatId: entry.key);
          }
        }
        await _deleteLocalPendingEmailFailures(db, localFailures);
        return true;
      });

  Future<bool> _withEmailDeletionSelection(
    List<Message> messages,
    Future<bool> Function(
      XmppDatabase,
      Map<int, Map<int, Message>>,
      List<Message>,
    )
    operation,
  ) async {
    try {
      return await _resolveEmailDeletionSelection(messages, operation);
    } on DeltaChatException {
      return false;
    } on DeltaSafeException {
      return false;
    } on EmailDeltaWorkerRuntimeException {
      return false;
    } on EmailProvisioningException {
      return false;
    } on EmailServiceStoppingException {
      return false;
    } on TimeoutException {
      return false;
    }
  }

  Future<bool> _resolveEmailDeletionSelection(
    List<Message> messages,
    Future<bool> Function(
      XmppDatabase,
      Map<int, Map<int, Message>>,
      List<Message>,
    )
    operation,
  ) async {
    if (messages.isEmpty) return false;
    if (_blocksRuntimeReentry || _nativeCleanupPending) {
      throw const EmailServiceStoppingException();
    }
    final db = await _databaseBuilder();
    final deltaMessages = <Message>[];
    final localFailures = <Message>[];
    for (final requested in messages) {
      final stored = await db.getMessageByStanzaID(
        requested.stanzaID,
        chatId: requested.chatId,
      );
      if (stored == null ||
          stored.deltaAccountId != requested.deltaAccountId ||
          stored.deltaChatId != requested.deltaChatId ||
          stored.deltaMsgId != requested.deltaMsgId) {
        return false;
      }
      if (stored.deltaMsgId != null) {
        deltaMessages.add(stored);
      } else {
        final chat = await db.getChat(stored.chatId);
        if (chat == null || !stored.isLocalPendingEmailFailureForChat(chat)) {
          return false;
        }
        localFailures.add(stored);
      }
    }
    if (deltaMessages.isEmpty) {
      return operation(db, {}, localFailures);
    }
    await _ensureReady();
    final activeAccountIds = _usableDeltaAccountIds(
      await _transport.accountIds(),
    );
    final candidates = <(String, String), Message>{};
    final wireSiblings = <(String, String)>{};
    for (final message in deltaMessages) {
      final List<Message> siblings;
      if (message.emailRfcGroupKey == null && message.emailPartRoot != null) {
        final view = await db
            .watchEmailMessage(
              chatId: message.chatId,
              stanzaId: message.stanzaID,
            )
            .first;
        if (view == null) return false;
        siblings = view.parts;
      } else {
        siblings = await _messageCandidatesForRfcGroup(
          db: db,
          message: message,
        );
      }
      wireSiblings.addAll(siblings.map((part) => (part.chatId, part.stanzaID)));
      for (final sibling in message.selectedEmailParts(siblings)) {
        candidates[(sibling.chatId, sibling.stanzaID)] = sibling;
      }
    }
    if (!wireSiblings.every(candidates.containsKey)) return false;
    final selected = <int, Map<int, Message>>{};
    for (final candidate in candidates.values) {
      final stored = await _resolveExactActiveStoredEmailMessage(
        candidate,
        activeAccountIds: activeAccountIds,
      );
      if (stored == null) return false;
      final id = stored.deltaMsgId;
      if (id == null || id <= _deltaMessageIdUnset) return false;
      final account = await _validatedActiveDeltaAccountIdForStoredMessage(
        stored,
        activeAccountIds: activeAccountIds,
      );
      if (account == null) return false;
      final parts = selected.putIfAbsent(account, () => {});
      final previous = parts[id];
      if (previous != null &&
          (previous.chatId != stored.chatId ||
              previous.stanzaID != stored.stanzaID)) {
        return false;
      }
      parts[id] = stored;
    }
    if (selected.isEmpty) return false;
    return operation(db, selected, localFailures);
  }

  Future<void> _deleteLocalPendingEmailFailures(
    XmppDatabase db,
    List<Message> messages,
  ) async {
    final idsByChat = <String, List<String>>{};
    for (final message in messages) {
      idsByChat.putIfAbsent(message.chatId, () => []).add(message.stanzaID);
    }
    for (final entry in idsByChat.entries) {
      await db.deleteMessagesLocally(
        selection: ChatDeletionSelection(
          chatId: entry.key,
          messageIds: entry.value,
        ),
      );
    }
  }

  Future<bool> setChatVisibility({
    required Chat chat,
    required int visibility,
  }) async {
    await _ensureReady();
    final account = await _accountBindingForChat(chat);
    final chatId = await _deltaChatIdForAccount(
      chat: chat,
      deltaAccountId: account.deltaAccountId,
    );
    if (chatId == null) {
      return false;
    }
    return _transport.setChatVisibility(
      chatId: chatId,
      visibility: visibility,
      accountId: account.deltaAccountId,
    );
  }

  Future<bool> downloadFullMessage(Message message) async {
    try {
      return await _downloadFullMessage(message);
    } on TimeoutException catch (error, stackTrace) {
      _log.fine('Email full message download timed out.', error, stackTrace);
      return false;
    } on DeltaChatException catch (error, stackTrace) {
      _log.fine('Email full message download failed.', error, stackTrace);
      return false;
    } on EmailProvisioningException catch (error, stackTrace) {
      _log.fine('Email full message download failed.', error, stackTrace);
      return false;
    } on EmailServiceStoppingException catch (error, stackTrace) {
      _log.fine('Email full message download failed.', error, stackTrace);
      return false;
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      _log.fine('Email full message download failed.', error, stackTrace);
      return false;
    } on DeltaSafeException catch (error, stackTrace) {
      _log.fine('Email full message download failed.', error, stackTrace);
      return false;
    } on StateError catch (error, stackTrace) {
      _log.fine('Email full message download failed.', error, stackTrace);
      return false;
    }
  }

  Future<bool> _downloadFullMessage(Message message) async {
    final deadline = DateTime.timestamp().add(_pendingEmailBodyDownloadTimeout);
    final deltaId = message.deltaMsgId;
    if (deltaId == null || deltaId <= _deltaMessageIdUnset) {
      return false;
    }
    final readyResult = await _withPendingEmailBodyDownloadBudgetResult(
      () async {
        await _ensureReady();
        return true;
      },
      deadline: deadline,
    );
    if (!readyResult.completed) {
      return false;
    }
    final accountResult = await _withPendingEmailBodyDownloadBudgetResult(
      () => _storedDeltaAccountIdForBodyHydration(message, deadline: deadline),
      deadline: deadline,
    );
    if (!accountResult.completed) {
      return false;
    }
    final accountId = accountResult.value;
    if (accountId == null) {
      return false;
    }
    final acceptedResult = await _downloadFullMessageWithPendingBudget(
      deltaMsgId: deltaId,
      accountId: accountId,
      deadline: deadline,
    );
    if (acceptedResult != true) {
      return false;
    }
    return _waitForFullMessageMaterial(
      message,
      accountId: accountId,
      deadline: deadline,
    );
  }

  void reportVisibleEmailContentMessages({
    required String chatId,
    required Iterable<Message> messages,
  }) {
    final storedChatId = chatId.trim();
    if (storedChatId.isEmpty) {
      return;
    }
    final visibleMessages = <EmailContentJobKey, Message>{};
    for (final message in messages) {
      final key = _emailContentJobKey(message);
      if (key == null) {
        continue;
      }
      visibleMessages[key] = message;
    }
    if (visibleMessages.isEmpty) {
      _visibleEmailContentMessagesByChatJid.remove(storedChatId);
    } else {
      _visibleEmailContentMessagesByChatJid[storedChatId] = visibleMessages;
    }
    _scheduleVisibleEmailContentPreparation();
  }

  void clearVisibleEmailContentMessages(String chatId) {
    final storedChatId = chatId.trim();
    if (storedChatId.isEmpty) {
      return;
    }
    _visibleEmailContentMessagesByChatJid.remove(storedChatId);
    _cancelUnwantedVisibleEmailContentTasks();
    _emitEmailContentPreparationSnapshot();
  }

  Future<bool> _hasStoredEmailFiles(EmailMessageView view) async {
    for (final attachment in view.attachments.values) {
      final path = attachment.path;
      if (path == null || !await File(path).exists()) return false;
    }
    return true;
  }

  Future<
    ({
      EmailPartManifest candidates,
      EmailPartManifest manifest,
      List<DeltaMessage> parts,
    })?
  >
  _loadNativeEmailParts(
    DeltaMessage selected, {
    required int accountId,
    required String? subject,
  }) async {
    final ids = await _transport.getMessageIdsByRfc724Mid(
      selected.id,
      accountId: accountId,
    );
    final candidates = EmailPartManifest.fromIds(ids);
    if (candidates == null || !candidates.ids.contains(selected.id)) {
      return null;
    }
    final fetched = await _transport.getMessages(ids, accountId: accountId);
    if (fetched.length != ids.length ||
        !setEquals(candidates.ids, fetched.map((part) => part.id).toSet()) ||
        fetched.any((part) => part.chatId != selected.chatId)) {
      return null;
    }
    final parts = selectEmailPartsBySubject(
      fetched,
      subject,
      (part) => part.subject,
    );
    final manifest = parts.length == fetched.length
        ? candidates
        : EmailPartManifest.fromIds(parts.map((part) => part.id));
    if (manifest == null || !manifest.ids.contains(selected.id)) return null;
    return (candidates: candidates, manifest: manifest, parts: parts);
  }

  Future<
    ({
      String mailbox,
      EmailPartManifest manifest,
      Map<Message, DeltaMessage> parts,
    })?
  >
  _loadLegacyEmailPartMembership(EmailMessageView view) async {
    final source = view.message;
    final mailbox = validatedEmailAddress(view.chat.accountJid);
    final accountId = source.deltaAccountId;
    if (mailbox == null ||
        accountId == null ||
        source.retracted ||
        normalizeEmailMessageId(source.originID) == null) {
      return null;
    }
    final accounts = _usableDeltaAccountIds(await _transport.accountIds());
    if (!accounts.contains(accountId) ||
        !sameNormalizedAddressValue(
          mailbox,
          await _validatedDeltaAccountAddress(accountId),
        )) {
      return null;
    }
    final native = await _validatedActiveDeltaMessage(
      source,
      activeAccountIds: accounts,
    );
    if (native == null || native.message.timestamp == null) return null;
    final group = await _loadNativeEmailParts(
      native.message,
      accountId: accountId,
      subject: source.subject,
    );
    if (group == null ||
        group.parts.any(
          (part) =>
              part.downloadIncomplete ||
              part.downloadState == DeltaDownloadState.undecipherable ||
              !sameNormalizedAddressValue(
                part.senderAddress,
                source.senderJid,
              ) ||
              part.timestamp != native.message.timestamp,
        )) {
      return null;
    }
    final rows = await _trackAppDatabaseOperation(
      () async => (await _databaseBuilder()).getMessagesByDeltaIds(
        group.manifest.ids,
        deltaAccountId: accountId,
        chatId: source.chatId,
      ),
    );
    if (rows.length != group.parts.length ||
        !setEquals(
          group.manifest.ids,
          rows.map((row) => row.deltaMsgId).nonNulls.toSet(),
        ) ||
        !rows.any(
          (row) =>
              row.stanzaID == source.stanzaID &&
              row.deltaMsgId == source.deltaMsgId,
        ) ||
        !haveCompatibleRfcEmailSubjects([source, ...rows]) ||
        rows.any(
          (row) =>
              row.retracted ||
              row.emailPartRoot != null ||
              row.senderJid != source.senderJid ||
              row.deltaChatId != source.deltaChatId ||
              row.originID != source.originID,
        )) {
      return null;
    }
    final nativeById = {for (final part in group.parts) part.id: part};
    return (
      mailbox: mailbox,
      manifest: group.manifest,
      parts: {for (final row in rows) row: nativeById[row.deltaMsgId]!},
    );
  }

  Future<void> refreshStoredEmailMime(EmailMessageView view) async {
    if (!_endpointConfig.smtpEnabled ||
        !isRunning ||
        (!view.needsMimeSectionRefresh && !view.needsLegacyMimeRepair) ||
        view.message.chatId != view.chat.chatId) {
      return;
    }
    final deadline = DateTime.timestamp().add(_pendingEmailBodyDownloadTimeout);
    final generation = _contentPreparationGeneration;
    final retainedBodies = <Message, DeltaMessageRfc822Body>{};
    try {
      final legacyResult = view.needsLegacyMimeRepair
          ? await _withPendingEmailBodyDownloadBudgetResult(
              () => _loadLegacyEmailPartMembership(view),
              deadline: deadline,
              pendingHydrationGeneration: generation,
            )
          : null;
      final legacy = legacyResult?.value;
      if (legacyResult != null && legacy == null) return;
      final canRepairSections =
          legacy != null ||
          (view.parts.any((part) => !part.hasMimeSectionProjection) &&
              view.storedContent != null);
      var retainedOriginalCount = 0;
      var hasRetainedMixedOriginal = false;
      for (final part in legacy?.parts.keys ?? view.parts) {
        if (legacy == null &&
            (!view.message.hasSameStoredEmailParts(part) ||
                !part.hasCurrentRfc822BodyContent ||
                part.retracted ||
                (part.emailOriginalEnvelope != null &&
                    (!canRepairSections || part.hasMimeSectionProjection)))) {
          continue;
        }
        final result = await _withPendingEmailBodyDownloadBudgetResult(
          () => getMessageRfc822Body(part),
          deadline: deadline,
          pendingHydrationGeneration: generation,
        );
        if (!result.completed) return;
        final mime = result.value;
        if (legacy != null && mime?.isOriginalEnvelope == true) {
          retainedOriginalCount += 1;
        }
        if (mime == null || !mime.isAvailable || mime.exceedsStoredTextLimit) {
          continue;
        }
        if (legacy != null && mime.isOriginalEnvelope && mime.isMixedBody) {
          hasRetainedMixedOriginal |= mime.hasBody;
        }
        if (mime.isMixedBody &&
            (!canRepairSections || part.hasMimeSectionProjection)) {
          continue;
        }
        final html = mime.displayPlainBody == null
            ? HtmlContentCodec.normalizeHtml(mime.htmlBody)
            : null;
        if (html != null) {
          final derived = await _withPendingEmailBodyDownloadBudgetResult(
            () => HtmlContentCodec.precacheEmailDerivations([html]),
            deadline: deadline,
            pendingHydrationGeneration: generation,
          );
          if (!derived.completed) return;
        }
        retainedBodies[part] = mime;
      }
      if (legacy != null &&
          (retainedOriginalCount != 1 || !hasRetainedMixedOriginal)) {
        return;
      }
      if ((legacy == null && retainedBodies.isEmpty) ||
          generation != _contentPreparationGeneration) {
        return;
      }
      await _trackAppDatabaseOperation(() async {
        final db = await _databaseBuilder();
        await db.transaction(() async {
          if (generation != _contentPreparationGeneration) return;
          final currentParts = <Message, Message>{};
          for (final part in legacy?.parts.keys ?? retainedBodies.keys) {
            final current = await db.getMessageByStanzaID(
              part.stanzaID,
              chatId: part.chatId,
            );
            if (current == null ||
                current.retracted ||
                current.emailPartRoot != part.emailPartRoot ||
                current.deltaAccountId != part.deltaAccountId ||
                current.deltaChatId != part.deltaChatId ||
                current.deltaMsgId != part.deltaMsgId ||
                current.senderJid != part.senderJid ||
                current.originID != part.originID ||
                current.subject != part.subject ||
                current.rfc822BodyStatus != part.rfc822BodyStatus ||
                current.body != part.body ||
                current.htmlBody != part.htmlBody) {
              if (legacy != null) return;
              continue;
            }
            currentParts[part] = current;
          }
          var repairedSections = false;
          for (final entry in currentParts.entries) {
            final current = entry.value;
            final sourcePart = legacy?.parts[entry.key];
            var next = legacy != null && sourcePart != null
                ? current.withEmailPartManifest(
                    mailbox: legacy.mailbox,
                    manifest: legacy.manifest,
                    hasFile: sourcePart.hasAttachmentMetadata,
                  )
                : current;
            final mime = retainedBodies[entry.key];
            if (mime != null) {
              final updated = await _refreshStoredMimePart(db, next, mime);
              repairedSections |=
                  mime.isMixedBody &&
                  !next.hasMimeSectionProjection &&
                  updated.hasMimeSectionProjection;
              next = updated;
            }
            if (next != current) await db.updateMessage(next);
          }
          if (repairedSections) {
            await db.repairChatSummaryFromMessages(view.message.chatId);
          }
        });
      });
    } on Exception catch (error) {
      if (!_isEmailContentReadFailure(error)) rethrow;
      _log.fine('Could not refresh stored email MIME.', error);
    }
  }

  Future<Message> _refreshStoredMimePart(
    XmppDatabase db,
    Message current,
    DeltaMessageRfc822Body mime,
  ) async {
    final prepared = await _messageWithRfc822BodyContent(
      message: current,
      rfc822Body: mime,
    );
    final projected = prepared.message;
    if (!projected.hasCurrentRfc822BodyContent) return current;
    final cleaned = LegacyShareMarker.cleanedBody(
      plainText: projected.body,
      html: projected.htmlBody,
    );
    final body = cleaned == null
        ? projected
        : LegacyShareMarker.withCleanedProjection(
            projected,
            rawBody: projected.body,
            cleanedBody: cleaned,
          );
    if (mime.isMixedBody) {
      final accountId = current.deltaAccountId;
      final deltaId = current.deltaMsgId;
      if (current.hasMimeSectionProjection ||
          accountId == null ||
          deltaId == null) {
        return current;
      }
      return _reconcileEmailBodyLinkMedia(
        db,
        body,
        prepared.linkMediaAction,
        accountId: accountId,
        deltaId: deltaId,
      );
    }
    if (current.emailOriginalEnvelope != null ||
        current.normalizedHtmlBody != body.normalizedHtmlBody ||
        ((current.body?.trim() ?? '') != (body.body?.trim() ?? '') &&
            !(current.body == null &&
                mime.displayPlainBody == null &&
                current.normalizedHtmlBody != null))) {
      return current;
    }
    return current.copyWith(
      pseudoMessageData: {
        ...?current.pseudoMessageData,
        'emailOriginalEnvelope': mime.isOriginalEnvelope,
      },
    );
  }

  Future<EmailMessageView?> loadEmailContent(EmailMessageView initial) async {
    final complete = initial.storedContent;
    final selected = initial.message;
    final mailbox = validatedEmailAddress(initial.chat.accountJid);
    final accountId = selected.deltaAccountId;
    if (mailbox == null ||
        accountId == null ||
        selected.retracted ||
        initial.chat.chatId != selected.chatId) {
      return null;
    }
    try {
      if (complete != null &&
          !complete.needsMimeSectionRefresh &&
          await _hasStoredEmailFiles(complete)) {
        return complete;
      }
      final accounts = _usableDeltaAccountIds(await _transport.accountIds());
      if (!accounts.contains(accountId) ||
          !sameNormalizedAddressValue(
            mailbox,
            await _validatedDeltaAccountAddress(accountId),
          )) {
        return null;
      }
      final native = await _validatedActiveDeltaMessage(
        selected,
        activeAccountIds: accounts,
      );
      if (native == null) return null;
      final consumer = _deltaConsumerForAccount(accountId);
      final deadline = DateTime.timestamp().add(
        _pendingEmailBodyDownloadTimeout,
      );
      for (var pass = 0; pass < 2; pass++) {
        final group = await _loadNativeEmailParts(
          native.message,
          accountId: accountId,
          subject: selected.subject,
        );
        if (group == null) return null;
        final (:candidates, :manifest, :parts) = group;
        if (complete != null &&
            (manifest.ids.length != complete.parts.length ||
                complete.parts.any(
                  (row) => !manifest.ids.contains(row.deltaMsgId),
                ))) {
          return null;
        }
        var downloaded = false;
        for (final part in parts) {
          final id = part.id;
          final result = await consumer.hydrateNativeMessage(
            part,
            contentSource: selected,
            partManifest: manifest,
          );
          if (result.chatId != selected.chatId ||
              result.message.downloadState ==
                  DeltaDownloadState.undecipherable) {
            return null;
          }
          if (!result.message.downloadIncomplete) continue;
          if (pass != 0) return null;
          final storedPart = await _trackAppDatabaseOperation(
            () async => (await _databaseBuilder()).getMessageByDeltaId(
              id,
              deltaAccountId: accountId,
              chatId: selected.chatId,
            ),
          );
          if (storedPart == null ||
              storedPart.deltaChatId != selected.deltaChatId ||
              storedPart.senderJid != selected.senderJid ||
              storedPart.retracted) {
            return null;
          }
          final download = await downloadAndHydrateFullMessage(
            storedPart,
            deadline: deadline,
          );
          if (!download.accepted || !download.settled || download.timedOut) {
            return null;
          }
          downloaded = true;
        }
        if (!downloaded) {
          final currentIds = await _transport.getMessageIdsByRfc724Mid(
            native.message.id,
            accountId: accountId,
          );
          if (currentIds.length == candidates.ids.length &&
              setEquals(candidates.ids, currentIds.toSet())) {
            break;
          }
          if (pass != 0) return null;
        }
      }
      return await _trackAppDatabaseOperation(() async {
        final db = await _databaseBuilder();
        final view = await db
            .watchEmailMessage(
              chatId: selected.chatId,
              stanzaId: selected.stanzaID,
            )
            .first;
        if (view == null ||
            view.chat.accountJid != initial.chat.accountJid ||
            view.message.deltaAccountId != accountId ||
            view.message.deltaChatId != selected.deltaChatId ||
            view.message.deltaMsgId != selected.deltaMsgId ||
            view.message.senderJid != selected.senderJid) {
          return null;
        }
        final stored = view.storedContent;
        return stored != null && await _hasStoredEmailFiles(stored)
            ? stored
            : null;
      });
    } on Exception catch (error) {
      if (!_isEmailContentReadFailure(error)) rethrow;
      _log.fine('Could not load the complete email.', error);
      return null;
    }
  }

  bool _isEmailContentReadFailure(Exception error) =>
      error is EmailDeltaWorkerRuntimeException ||
      error is DeltaSafeException ||
      error is DeltaChatException ||
      error is TimeoutException ||
      error is IOException ||
      error is FormatException ||
      error is EmailProvisioningException ||
      error is EmailServiceException;

  Future<bool> requestEmailContentPreparation(
    Message message, {
    EmailContentPreparationPriority priority =
        EmailContentPreparationPriority.manual,
  }) async {
    final effectiveMessage = await _resolveActiveStoredEmailContentProjection(
      message,
      activeAccountIds: _usableDeltaAccountIds(await _transport.accountIds()),
    );
    if (effectiveMessage == null) {
      return false;
    }
    return _prepareResolvedEmailContent(effectiveMessage, priority: priority);
  }

  Future<bool> _prepareResolvedEmailContent(
    Message effectiveMessage, {
    required EmailContentPreparationPriority priority,
  }) async {
    final key = _emailContentJobKey(effectiveMessage);
    if (key == null) {
      return false;
    }
    if (effectiveMessage.rfc822BodyContentUnavailable &&
        effectiveMessage.hasCurrentEmailBodyProjection) {
      return false;
    }
    final source = _emailHtmlSource(effectiveMessage);
    if (_emailContentPreparationComplete(effectiveMessage, source)) {
      return true;
    }
    final completer = Completer<bool>();
    _emailContentPreparationWaiters
        .putIfAbsent(key, () => <Completer<bool>>[])
        .add(completer);
    final queued = _enqueueEmailContentPreparation(
      effectiveMessage,
      source,
      priority: priority,
    );
    if (!queued) {
      _completeEmailContentPreparationWaiters(key, false);
    } else {
      _drainEmailContentPreparationQueues();
    }
    return await completer.future;
  }

  Future<bool> requestEmailOriginalContentPreparation(
    Message message, {
    EmailContentPreparationPriority priority =
        EmailContentPreparationPriority.manual,
  }) async {
    final effectiveMessage = await _resolveActiveStoredEmailContentProjection(
      message,
      activeAccountIds: _usableDeltaAccountIds(await _transport.accountIds()),
    );
    if (effectiveMessage == null) {
      return false;
    }
    final key = _emailContentJobKey(effectiveMessage);
    if (key == null) {
      return false;
    }
    final cachedHtml = _emailOriginalHtmlByKey[key]?.trim();
    if (cachedHtml != null && cachedHtml.isNotEmpty) {
      return true;
    }
    if (_emailOriginalLoadingKeys.contains(key)) {
      return false;
    }
    _emailOriginalLoadingKeys.add(key);
    _emailOriginalUnavailableKeys.remove(key);
    _emitEmailOriginalContentSnapshot();
    final generation = _originalContentGeneration;
    return await _runEmailOriginalContentPreparation(
      key: key,
      message: effectiveMessage,
      priority: priority,
      generation: generation,
    );
  }

  Future<Message?> _resolveStoredEmailReplyProjection(Message message) {
    return _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      final current = await db.getMessageByStanzaID(
        message.stanzaID,
        chatId: message.chatId,
      );
      if (current != null) {
        if (current.chatId != message.chatId ||
            (message.emailRfcGroupKey != null &&
                !message.hasSameEmailRfcGroup(current))) {
          return null;
        }
        return current;
      }
      final wireMessageId = genuineEmailMessageId(message.originID);
      if (wireMessageId == null || message.emailRfcGroupKey == null) {
        return null;
      }
      final wireGroup = (await db.getEmailMessagesByRfcGroup(
        chatId: message.chatId,
        originID: wireMessageId,
      )).where(message.hasSameEmailRfcGroup).toList(growable: false);
      if (wireGroup.isEmpty) {
        return null;
      }
      return _preferredStoredEmailProjection(wireGroup);
    });
  }

  Future<Message?> _resolveExactActiveStoredEmailMessage(
    Message message, {
    required List<int> activeAccountIds,
  }) {
    if (activeAccountIds.isEmpty) {
      return Future<Message?>.value();
    }
    final activeAccounts = activeAccountIds.toSet();
    return _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      final stored = await db.getMessageByStanzaID(
        message.stanzaID,
        chatId: message.chatId,
      );
      if (!_isExactActiveStoredEmailMessage(
        candidate: stored,
        requested: message,
        activeAccountIds: activeAccounts,
      )) {
        return null;
      }
      return stored;
    });
  }

  Future<Message?> _resolveActiveStoredEmailContentProjection(
    Message message, {
    required List<int> activeAccountIds,
  }) {
    if (activeAccountIds.isEmpty) {
      return Future<Message?>.value();
    }
    final activeAccounts = activeAccountIds.toSet();
    return _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      final stored = await db.getMessageByStanzaID(
        message.stanzaID,
        chatId: message.chatId,
      );
      if (_isExactActiveStoredEmailMessage(
        candidate: stored,
        requested: message,
        activeAccountIds: activeAccounts,
      )) {
        return stored;
      }
      final wireMessageId = genuineEmailMessageId(message.originID);
      if (wireMessageId == null || message.emailRfcGroupKey == null) {
        return null;
      }
      final activeCandidates =
          (await db.getEmailMessagesByRfcGroup(
                chatId: message.chatId,
                originID: wireMessageId,
              ))
              .where((candidate) {
                return message.hasSameEmailRfcGroup(candidate) &&
                    candidate.isEmailBacked &&
                    activeAccounts.contains(candidate.deltaAccountId);
              })
              .toList(growable: false);
      final resolvedAccountIds = activeCandidates
          .map((candidate) => candidate.deltaAccountId)
          .whereType<int>()
          .toSet();
      if (resolvedAccountIds.length != 1 || activeCandidates.isEmpty) {
        return null;
      }
      return _preferredStoredEmailProjection(activeCandidates);
    });
  }

  bool _isExactActiveStoredEmailMessage({
    required Message? candidate,
    required Message requested,
    required Set<int> activeAccountIds,
  }) {
    if (candidate == null ||
        candidate.chatId != requested.chatId ||
        !candidate.isEmailBacked ||
        !activeAccountIds.contains(candidate.deltaAccountId)) {
      return false;
    }
    if (requested.emailRfcGroupKey != null &&
        !requested.hasSameEmailRfcGroup(candidate)) {
      return false;
    }
    final accountId = candidate.deltaAccountId;
    final chatId = candidate.deltaChatId;
    final messageId = candidate.deltaMsgId;
    return accountId != null &&
        accountId > DeltaAccountDefaults.legacyId &&
        chatId != null &&
        chatId > DeltaChatId.none &&
        messageId != null &&
        messageId > _deltaMessageIdUnset;
  }

  Future<bool> _runEmailOriginalContentPreparation({
    required EmailContentJobKey key,
    required Message message,
    required EmailContentPreparationPriority priority,
    required int generation,
  }) async {
    final stopwatch = Stopwatch()..start();
    final traceId = _nextTraceId('email.originalContentPreparation');
    var result = 'failed';
    String? html;
    var unavailable = false;
    final deadline = DateTime.timestamp().add(_pendingEmailBodyDownloadTimeout);
    bool isCanceled() {
      return generation != _originalContentGeneration ||
          !_emailOriginalLoadingKeys.contains(key);
    }

    try {
      _traceEmailOperation(
        'email.originalContentPreparation',
        'start',
        id: traceId,
        fields: <String, Object?>{
          'accountId': key.deltaAccountId,
          'chatId': key.deltaChatId,
          'deltaMsgId': key.deltaMsgId,
          'priority': priority.name,
        },
      );
      final content = await _loadEmailOriginalHtml(
        message,
        deadline: deadline,
        isCanceled: isCanceled,
      );
      result = content.result;
      html = content.html;
      unavailable = content.unavailable;
    } on TimeoutException catch (error, stackTrace) {
      _log.fine(
        'Email original content preparation timed out.',
        error,
        stackTrace,
      );
      result = 'timeout';
    } on DeltaChatException catch (error, stackTrace) {
      _log.fine(
        'Email original content preparation failed.',
        error,
        stackTrace,
      );
    } on EmailProvisioningException catch (error, stackTrace) {
      _log.fine(
        'Email original content preparation failed.',
        error,
        stackTrace,
      );
    } on EmailServiceStoppingException catch (error, stackTrace) {
      _log.fine(
        'Email original content preparation failed.',
        error,
        stackTrace,
      );
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      _log.fine(
        'Email original content preparation failed.',
        error,
        stackTrace,
      );
    } on DeltaSafeException catch (error, stackTrace) {
      _log.fine(
        'Email original content preparation failed.',
        error,
        stackTrace,
      );
    } on StateError catch (error, stackTrace) {
      _log.fine(
        'Email original content preparation failed.',
        error,
        stackTrace,
      );
    } finally {
      _traceEmailOperation(
        'email.originalContentPreparation',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'accountId': key.deltaAccountId,
          'chatId': key.deltaChatId,
          'deltaMsgId': key.deltaMsgId,
          'priority': priority.name,
          'result': result,
          'elapsedMs': stopwatch.elapsedMilliseconds,
        },
      );
    }
    if (generation != _originalContentGeneration ||
        !_emailOriginalLoadingKeys.contains(key)) {
      return false;
    }
    _emailOriginalLoadingKeys.remove(key);
    if (html?.trim().isNotEmpty == true) {
      _emailOriginalHtmlByKey[key] = html!;
      _emailOriginalUnavailableKeys.remove(key);
      _emitEmailOriginalContentSnapshot();
      return true;
    }
    if (unavailable) {
      _emailOriginalUnavailableKeys.add(key);
    }
    _emitEmailOriginalContentSnapshot();
    return false;
  }

  Future<({String? html, bool unavailable, String result})>
  _loadEmailOriginalHtml(
    Message message, {
    required DateTime deadline,
    required bool Function() isCanceled,
  }) async {
    String? fullHtml;
    var transientFailure = false;
    if (!message.hasRfc822BodyContent ||
        !message.hasCurrentEmailBodyProjection) {
      ({String? html, bool settled, bool timedOut}) rfc822Hydration = (
        html: null,
        settled: false,
        timedOut: false,
      );
      try {
        rfc822Hydration = await hydrateStoredRfc822BodyContent(
          message,
          deadline: deadline,
          isCanceled: isCanceled,
        );
      } on TimeoutException catch (error, stackTrace) {
        _log.fine(
          'Email original RFC822 hydration timed out.',
          error,
          stackTrace,
        );
        transientFailure = true;
      } on DeltaChatException catch (error, stackTrace) {
        _log.fine('Email original RFC822 hydration failed.', error, stackTrace);
        transientFailure = true;
      } on EmailProvisioningException catch (error, stackTrace) {
        _log.fine('Email original RFC822 hydration failed.', error, stackTrace);
        transientFailure = true;
      } on EmailServiceStoppingException catch (error, stackTrace) {
        _log.fine('Email original RFC822 hydration failed.', error, stackTrace);
        transientFailure = true;
      } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
        _log.fine('Email original RFC822 hydration failed.', error, stackTrace);
        transientFailure = true;
      } on DeltaSafeException catch (error, stackTrace) {
        _log.fine('Email original RFC822 hydration failed.', error, stackTrace);
        transientFailure = true;
      } on StateError catch (error, stackTrace) {
        _log.fine('Email original RFC822 hydration failed.', error, stackTrace);
        transientFailure = true;
      }
      final hydratedHtml = rfc822Hydration.html?.trim();
      if (hydratedHtml != null && hydratedHtml.isNotEmpty) {
        fullHtml = hydratedHtml;
      }
      if (rfc822Hydration.timedOut || isCanceled()) {
        return (html: null, unavailable: false, result: 'timeout');
      }
      if (message.rfc822BodyStatus.isPendingDownload &&
          !rfc822Hydration.settled &&
          (fullHtml == null || fullHtml.trim().isEmpty)) {
        return (html: null, unavailable: false, result: 'pendingDownload');
      }
    } else {
      fullHtml = message.normalizedHtmlBody;
    }
    if (fullHtml == null || fullHtml.trim().isEmpty) {
      try {
        final fullHtmlResult = await _getMessageFullHtmlWithBudget(
          message,
          deadline: deadline,
          isCanceled: isCanceled,
        );
        if (fullHtmlResult.timedOut) {
          return (html: null, unavailable: false, result: 'timeout');
        }
        if (!fullHtmlResult.definitive) {
          return (html: null, unavailable: false, result: 'missingAccount');
        }
        fullHtml = fullHtmlResult.html;
      } on TimeoutException catch (error, stackTrace) {
        _log.fine('Email original full HTML timed out.', error, stackTrace);
        return (html: null, unavailable: false, result: 'timeout');
      } on DeltaChatException catch (error, stackTrace) {
        _log.fine('Email original full HTML failed.', error, stackTrace);
        return (html: null, unavailable: false, result: 'failed');
      } on EmailProvisioningException catch (error, stackTrace) {
        _log.fine('Email original full HTML failed.', error, stackTrace);
        return (html: null, unavailable: false, result: 'failed');
      } on EmailServiceStoppingException catch (error, stackTrace) {
        _log.fine('Email original full HTML failed.', error, stackTrace);
        return (html: null, unavailable: false, result: 'failed');
      } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
        _log.fine('Email original full HTML failed.', error, stackTrace);
        return (html: null, unavailable: false, result: 'failed');
      } on DeltaSafeException catch (error, stackTrace) {
        _log.fine('Email original full HTML failed.', error, stackTrace);
        return (html: null, unavailable: false, result: 'failed');
      } on StateError catch (error, stackTrace) {
        _log.fine('Email original full HTML failed.', error, stackTrace);
        return (html: null, unavailable: false, result: 'failed');
      }
    }
    if (fullHtml == null || fullHtml.trim().isEmpty) {
      if (transientFailure) {
        return (html: null, unavailable: false, result: 'failed');
      }
      return (html: null, unavailable: true, result: 'unavailable');
    }
    return (html: fullHtml, unavailable: false, result: 'stored');
  }

  EmailContentJobKey? _emailContentJobKey(Message message) {
    final deltaId = message.deltaMsgId;
    final deltaAccountId = message.deltaAccountId;
    final deltaChatId = message.deltaChatId;
    if (!message.isEmailBacked ||
        deltaId == null ||
        deltaAccountId == null ||
        deltaChatId == null ||
        deltaId <= _deltaMessageIdUnset) {
      return null;
    }
    return EmailContentJobKey(
      deltaAccountId: deltaAccountId,
      deltaChatId: deltaChatId,
      deltaMsgId: deltaId,
    );
  }

  void _scheduleVisibleEmailContentPreparation() {
    for (final messagesByKey in _visibleEmailContentMessagesByChatJid.values) {
      for (final message in messagesByKey.values) {
        _enqueueEmailContentPreparation(
          message,
          _emailHtmlSource(message),
          priority: EmailContentPreparationPriority.visible,
        );
      }
    }
    _drainEmailContentPreparationQueues();
  }

  bool _enqueueEmailContentPreparation(
    Message message,
    EmailHtmlSource? source, {
    required EmailContentPreparationPriority priority,
  }) {
    final key = _emailContentJobKey(message);
    if (key == null) {
      return false;
    }
    if (message.rfc822BodyContentUnavailable &&
        message.hasCurrentEmailBodyProjection) {
      return false;
    }
    if (_emailContentPreparationComplete(
      message,
      source,
      includeTextSource: priority == EmailContentPreparationPriority.visible,
    )) {
      _recordEmailContentPreparationSuccess(key, message);
      _completeEmailContentPreparationWaiters(key, true);
      return true;
    }
    if (_emailContentRetryDeferred(
      key: key,
      message: message,
      priority: priority,
    )) {
      return false;
    }
    if (_emailContentNeedsBodyHydration(message)) {
      _enqueueEmailContentBodyHydration(key: key, message: message);
      return true;
    }
    if (source != null && source.cached == null) {
      _enqueueEmailHtmlDerivation(key: key, message: message, source: source);
      if (_emailContentBodyUsable(message, source)) {
        _recordEmailContentPreparationSuccess(key, message);
        _completeEmailContentPreparationWaiters(key, true);
      }
      return true;
    }
    if (_emailContentBodyUsable(message, source)) {
      _recordEmailContentPreparationSuccess(key, message);
      _completeEmailContentPreparationWaiters(key, true);
      return true;
    }
    return false;
  }

  void _enqueueEmailContentBodyHydration({
    required EmailContentJobKey key,
    required Message message,
  }) {
    final existing = _emailContentBodyTasksByKey[key];
    if (existing != null) {
      return;
    }
    final task = _EmailContentBodyTask(
      key: key,
      message: message,
      queuedAt: DateTime.timestamp(),
      generation: _contentPreparationGeneration,
    );
    _emailContentBodyTasksByKey[key] = task;
    _emailContentBodyPendingTasks.add(task);
    _emitEmailContentPreparationSnapshot();
  }

  void _enqueueEmailHtmlDerivation({
    required EmailContentJobKey key,
    required Message message,
    required EmailHtmlSource source,
  }) {
    final digest = source.digest;
    final existing = _emailContentHtmlDerivationTasksByDigest[digest];
    if (existing != null) {
      existing.messagesByKey[key] = message;
      _emitEmailContentPreparationSnapshot();
      return;
    }
    final task = _EmailContentHtmlDerivationTask(
      source: source,
      queuedAt: DateTime.timestamp(),
      generation: _contentPreparationGeneration,
    )..messagesByKey[key] = message;
    _emailContentHtmlDerivationTasksByDigest[digest] = task;
    _emailContentHtmlDerivationPendingTasks.add(task);
    _emitEmailContentPreparationSnapshot();
  }

  void _drainEmailContentPreparationQueues() {
    _drainEmailContentBodyQueue();
    _drainEmailContentHtmlDerivationQueue();
  }

  void _drainEmailContentBodyQueue() {
    while (_emailContentBodyActiveCount <
            _pendingEmailBodyDownloadConcurrentOps &&
        _emailContentBodyPendingTasks.isNotEmpty) {
      final task = _emailContentBodyPendingTasks.removeFirst();
      if (task.generation != _contentPreparationGeneration ||
          !identical(_emailContentBodyTasksByKey[task.key], task)) {
        continue;
      }
      task.started = true;
      _emailContentBodyActiveCount += 1;
      unawaited(_runEmailContentBodyTask(task));
    }
    _emitEmailContentPreparationSnapshot();
  }

  void _drainEmailContentHtmlDerivationQueue() {
    while (_emailContentHtmlDerivationActiveCount <
            _emailHtmlDerivationConcurrentOps &&
        _emailContentHtmlDerivationPendingTasks.isNotEmpty) {
      final task = _emailContentHtmlDerivationPendingTasks.removeFirst();
      if (task.generation != _contentPreparationGeneration ||
          !identical(
            _emailContentHtmlDerivationTasksByDigest[task.digest],
            task,
          )) {
        continue;
      }
      task.started = true;
      _emailContentHtmlDerivationActiveCount += 1;
      unawaited(_runEmailContentHtmlDerivationTask(task));
    }
    _emitEmailContentPreparationSnapshot();
  }

  Future<void> _runEmailContentBodyTask(_EmailContentBodyTask task) async {
    final startedAt = DateTime.timestamp();
    final deadline = startedAt.add(_pendingEmailBodyDownloadTimeout);
    final stopwatch = Stopwatch()..start();
    final traceId = _nextTraceId('email.contentBodyPreparation');
    var result = 'failed';
    var usable = false;
    var retryFailure = true;
    try {
      _traceEmailOperation(
        'email.contentBodyPreparation',
        'start',
        id: traceId,
        fields: <String, Object?>{
          'accountId': task.key.deltaAccountId,
          'chatId': task.key.deltaChatId,
          'deltaMsgId': task.key.deltaMsgId,
          'queueWaitMs': startedAt.difference(task.queuedAt).inMilliseconds,
        },
      );
      final currentBeforeHydration = await _messageForEmailContentKey(
        task,
        deadline: deadline,
      );
      if (currentBeforeHydration == null) {
        result = 'missingStoredMessage';
        return;
      }
      task.message = currentBeforeHydration;
      final source = _emailHtmlSource(currentBeforeHydration);
      if (_emailContentPreparationComplete(
        currentBeforeHydration,
        source,
        includeTextSource: true,
      )) {
        usable = true;
        result = 'alreadyStored';
        return;
      }
      if (currentBeforeHydration.rfc822BodyContentUnavailable &&
          currentBeforeHydration.hasCurrentEmailBodyProjection) {
        retryFailure = false;
        result = 'alreadyUnavailable';
        return;
      }
      if (!_emailContentNeedsBodyHydration(currentBeforeHydration)) {
        retryFailure = false;
        usable = _emailContentBodyUsable(currentBeforeHydration, source);
        if (source != null && source.cached == null) {
          _enqueueEmailHtmlDerivation(
            key: task.key,
            message: currentBeforeHydration,
            source: source,
          );
          result = 'htmlDerivationQueued';
        } else {
          result = 'notHydratable';
        }
        return;
      }
      task.loadingIndicatorVisible =
          !currentBeforeHydration.hasCurrentRfc822BodyContent;
      _emitEmailContentPreparationSnapshot();
      final EmailFullMessageHydrationResult hydration;
      if (currentBeforeHydration.rfc822BodyStatus.isPendingDownload) {
        hydration = await downloadAndHydrateFullMessage(
          currentBeforeHydration,
          deadline: deadline,
          pendingHydrationGeneration: task.generation,
          isCanceled: () => _emailContentBodyTaskCanceled(task),
        );
      } else {
        final cached = await hydrateStoredRfc822BodyContent(
          currentBeforeHydration,
          deadline: deadline,
          pendingHydrationGeneration: task.generation,
          isCanceled: () => _emailContentBodyTaskCanceled(task),
        );
        hydration = EmailFullMessageHydrationResult(
          accepted: true,
          html: cached.html,
          settled: cached.settled,
          timedOut: cached.timedOut,
          bodyAvailable: cached.settled,
        );
      }
      if (hydration.timedOut) {
        result = 'timeout';
      } else if (!hydration.accepted) {
        result = 'rejected';
      } else {
        final current = await _messageForEmailContentKey(
          task,
          deadline: deadline,
        );
        if (current != null) {
          task.message = current;
          final currentHtml = _emailHtmlSource(current);
          if (currentHtml != null && currentHtml.cached == null) {
            _enqueueEmailHtmlDerivation(
              key: task.key,
              message: current,
              source: currentHtml,
            );
          }
          usable = _emailContentBodyUsable(current, currentHtml);
          result = hydration.settled || usable ? 'stored' : 'unsettled';
        } else {
          result = 'missingStoredMessage';
        }
      }
    } on TimeoutException catch (error, stackTrace) {
      _log.fine('Email content body preparation timed out.', error, stackTrace);
      result = 'timeout';
    } on DeltaChatException catch (error, stackTrace) {
      _log.fine('Email content body preparation failed.', error, stackTrace);
    } on EmailProvisioningException catch (error, stackTrace) {
      _log.fine('Email content body preparation failed.', error, stackTrace);
    } on EmailServiceStoppingException catch (error, stackTrace) {
      _log.fine('Email content body preparation failed.', error, stackTrace);
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      _log.fine('Email content body preparation failed.', error, stackTrace);
    } on DeltaSafeException catch (error, stackTrace) {
      _log.fine('Email content body preparation failed.', error, stackTrace);
    } on StateError catch (error, stackTrace) {
      _log.fine('Email content body preparation failed.', error, stackTrace);
    } finally {
      final sameGeneration = task.generation == _contentPreparationGeneration;
      if (sameGeneration) {
        final ownsBookkeeping = identical(
          _emailContentBodyTasksByKey[task.key],
          task,
        );
        if (ownsBookkeeping) {
          _emailContentBodyTasksByKey.remove(task.key);
        }
        if (task.started && _emailContentBodyActiveCount > 0) {
          _emailContentBodyActiveCount -= 1;
        }
        if (ownsBookkeeping) {
          final htmlDerivationPending = _emailHtmlDerivationTaskContains(
            task.key,
          );
          if (usable && !task.message.needsEmailTextSource) {
            _recordEmailContentPreparationSuccess(task.key, task.message);
          } else if (retryFailure &&
              (!htmlDerivationPending || task.message.needsEmailTextSource)) {
            _recordEmailContentPreparationFailure(task.key, task.message);
          }
          if (usable || !htmlDerivationPending) {
            _completeEmailContentPreparationWaiters(task.key, usable);
          }
        }
        _traceEmailOperation(
          'email.contentBodyPreparation',
          'end',
          id: traceId,
          fields: <String, Object?>{
            'accountId': task.key.deltaAccountId,
            'chatId': task.key.deltaChatId,
            'deltaMsgId': task.key.deltaMsgId,
            'result': result,
            'usable': usable,
            'elapsedMs': stopwatch.elapsedMilliseconds,
          },
        );
        _emitEmailContentPreparationSnapshot();
        _drainEmailContentPreparationQueues();
      }
    }
  }

  bool _emailContentBodyTaskCanceled(_EmailContentBodyTask task) {
    return task.generation != _contentPreparationGeneration ||
        !identical(_emailContentBodyTasksByKey[task.key], task);
  }

  Future<Message?> _messageForEmailContentKey(
    _EmailContentBodyTask task, {
    required DateTime deadline,
  }) async {
    final result = await _withPendingEmailBodyDownloadBudgetResult(
      () async {
        final db = await _databaseBuilder();
        final current = await db.getMessageByStanzaID(
          task.message.stanzaID,
          chatId: task.message.chatId,
        );
        if (current == null || _emailContentJobKey(current) != task.key) {
          return null;
        }
        return current;
      },
      deadline: deadline,
      pendingHydrationGeneration: task.generation,
      isCanceled: () => _emailContentBodyTaskCanceled(task),
    );
    return result.completed ? result.value : null;
  }

  Future<void> _runEmailContentHtmlDerivationTask(
    _EmailContentHtmlDerivationTask task,
  ) async {
    final startedAt = DateTime.timestamp();
    final deadline = startedAt.add(_emailHtmlDerivationTimeout);
    final stopwatch = Stopwatch()..start();
    final traceId = _nextTraceId('email.contentHtmlDerivation');
    var result = 'failed';
    EmailHtmlDerivation? derivation;
    try {
      _traceEmailOperation(
        'email.contentHtmlDerivation',
        'start',
        id: traceId,
        fields: <String, Object?>{
          'digest': task.digest,
          'messageCount': task.messagesByKey.length,
          'queueWaitMs': startedAt.difference(task.queuedAt).inMilliseconds,
        },
      );
      final derived = await _withPendingEmailBodyDownloadBudgetResult(
        () async {
          await task.source.precache();
          return task.source.cached;
        },
        deadline: deadline,
        pendingHydrationGeneration: task.generation,
      );
      if (!derived.completed) {
        result = 'timeout';
      } else {
        derivation = derived.value;
        result = derivation == null ? 'missingDerivation' : 'derived';
      }
    } on StateError catch (error, stackTrace) {
      _log.fine('Email HTML derivation failed.', error, stackTrace);
    } finally {
      final sameGeneration = task.generation == _contentPreparationGeneration;
      if (sameGeneration) {
        var ownsBookkeeping = identical(
          _emailContentHtmlDerivationTasksByDigest[task.digest],
          task,
        );
        var usableByKey = <EmailContentJobKey, bool>{};
        if (ownsBookkeeping) {
          usableByKey = await _settleEmailHtmlDerivationTask(
            task,
            derivation: derivation,
            deadline: deadline,
            isCanceled: () => _emailContentHtmlDerivationTaskCanceled(task),
          );
          ownsBookkeeping =
              task.generation == _contentPreparationGeneration &&
              identical(
                _emailContentHtmlDerivationTasksByDigest[task.digest],
                task,
              );
        }
        if (ownsBookkeeping) {
          _emailContentHtmlDerivationTasksByDigest.remove(task.digest);
          for (final entry in task.messagesByKey.entries) {
            final usable = usableByKey[entry.key] ?? false;
            if (usable) {
              _recordEmailContentPreparationSuccess(entry.key, entry.value);
            } else {
              _recordEmailContentPreparationFailure(entry.key, entry.value);
            }
            _completeEmailContentPreparationWaiters(entry.key, usable);
          }
        }
        if (task.started && _emailContentHtmlDerivationActiveCount > 0) {
          _emailContentHtmlDerivationActiveCount -= 1;
        }
        _traceEmailOperation(
          'email.contentHtmlDerivation',
          'end',
          id: traceId,
          fields: <String, Object?>{
            'digest': task.digest,
            'messageCount': task.messagesByKey.length,
            'result': result,
            'elapsedMs': stopwatch.elapsedMilliseconds,
          },
        );
        _emitEmailContentPreparationSnapshot();
        _drainEmailContentPreparationQueues();
      }
    }
  }

  bool _emailContentHtmlDerivationTaskCanceled(
    _EmailContentHtmlDerivationTask task,
  ) {
    return task.generation != _contentPreparationGeneration ||
        !identical(_emailContentHtmlDerivationTasksByDigest[task.digest], task);
  }

  Future<Map<EmailContentJobKey, bool>> _settleEmailHtmlDerivationTask(
    _EmailContentHtmlDerivationTask task, {
    required EmailHtmlDerivation? derivation,
    required DateTime deadline,
    required bool Function() isCanceled,
  }) async {
    final usableByKey = <EmailContentJobKey, bool>{};
    if (derivation == null) {
      for (final key in task.messagesByKey.keys) {
        usableByKey[key] = false;
      }
      return usableByKey;
    }
    final settledResult = await _withPendingEmailBodyDownloadBudgetResult(
      () => _trackAppDatabaseOperation(() async {
        if (!_pendingEmailBodyHydrationCanContinue(
          deadline: deadline,
          pendingHydrationGeneration: task.generation,
          isCanceled: isCanceled,
        )) {
          return false;
        }
        final db = await _databaseBuilder();
        if (!_pendingEmailBodyHydrationCanContinue(
          deadline: deadline,
          pendingHydrationGeneration: task.generation,
          isCanceled: isCanceled,
        )) {
          return false;
        }
        for (final entry in task.messagesByKey.entries) {
          final message = await db.getMessageByStanzaID(
            entry.value.stanzaID,
            chatId: entry.value.chatId,
          );
          if (message == null ||
              message.normalizedHtmlBody != task.source.normalizedHtml) {
            usableByKey[entry.key] = false;
            continue;
          }
          final settled = _messageSettledAfterHtmlDerivation(
            message: message,
            derivation: derivation,
          );
          final reconciled = settled.rfc822BodyStatus.isPendingDownload
              ? settled
              : await syncEmailLinkMediaMetadataFromText(
                  db: db,
                  message: settled,
                  deltaAccountId: entry.key.deltaAccountId,
                  deltaMsgId: entry.key.deltaMsgId,
                  text: settled.body,
                );
          usableByKey[entry.key] = _emailContentPreparationComplete(
            reconciled,
            _emailHtmlSource(reconciled, previous: task.source),
          );
          if (reconciled == message) {
            continue;
          }
          if (!_pendingEmailBodyHydrationCanContinue(
            deadline: deadline,
            pendingHydrationGeneration: task.generation,
            isCanceled: isCanceled,
          )) {
            return false;
          }
          await db.updateMessage(reconciled);
          if (!_pendingEmailBodyHydrationCanContinue(
            deadline: deadline,
            pendingHydrationGeneration: task.generation,
            isCanceled: isCanceled,
          )) {
            return false;
          }
          await db.repairChatSummaryFromMessages(reconciled.chatId);
        }
        return true;
      }),
      deadline: deadline,
      pendingHydrationGeneration: task.generation,
      isCanceled: isCanceled,
    );
    if (!settledResult.completed || settledResult.value != true) {
      for (final key in task.messagesByKey.keys) {
        usableByKey[key] = false;
      }
      return usableByKey;
    }
    for (final key in task.messagesByKey.keys) {
      usableByKey.putIfAbsent(key, () => false);
    }
    return usableByKey;
  }

  Message _messageSettledAfterHtmlDerivation({
    required Message message,
    required EmailHtmlDerivation derivation,
  }) {
    final existingBody = message.body?.trim();
    final safePlainBody =
        existingBody?.isNotEmpty == true &&
            !HtmlContentCodec.looksLikeCssBodyText(existingBody!)
        ? existingBody
        : null;
    final visibleHtmlText = derivation.visibleBodyText.trim();
    if (message.rfc822BodyStatus.isPendingDownload) {
      return message;
    }
    if (!_emailHtmlDerivationHasRenderableContent(derivation)) {
      if (safePlainBody != null) {
        return message.copyWith(
          htmlBody: null,
          rfc822BodyStatus: EmailRfc822BodyStatus.hydrated,
          pseudoMessageData: message.pseudoMessageDataWithoutRfc822BodyStatus,
        );
      }
      return message.copyWith(
        body: null,
        htmlBody: null,
        rfc822BodyStatus: EmailRfc822BodyStatus.unavailable,
        pseudoMessageData: message.pseudoMessageDataWithoutRfc822BodyStatus,
      );
    }
    return message.copyWith(
      body: safePlainBody ?? (visibleHtmlText.isEmpty ? null : visibleHtmlText),
      htmlBody: message.normalizedHtmlBody,
      rfc822BodyStatus: EmailRfc822BodyStatus.hydrated,
      pseudoMessageData: safePlainBody == null
          ? {
              ...?message.pseudoMessageDataWithoutRfc822BodyStatus,
              ...EmailTextSource.html.data(),
            }
          : message.pseudoMessageDataWithoutRfc822BodyStatus,
    );
  }

  bool _emailContentNeedsBodyHydration(Message message) =>
      message.rfc822BodyStatus.isPendingDownload ||
      (hasActiveSession && !message.hasCurrentEmailBodyProjection) ||
      (_acceptsRuntimeWork && message.needsEmailTextSource);

  bool _emailContentPreparationComplete(
    Message message,
    EmailHtmlSource? source, {
    bool includeTextSource = false,
  }) {
    if (!message.hasCurrentEmailBodyProjection ||
        (includeTextSource &&
            _acceptsRuntimeWork &&
            message.needsEmailTextSource)) {
      return false;
    }
    if (message.rfc822BodyContentUnavailable) {
      return false;
    }
    if (message.rfc822BodyStatus.isPendingDownload) {
      return false;
    }
    if (source != null && source.cached == null) {
      return false;
    }
    return _emailContentBodyUsable(message, source);
  }

  bool _emailContentBodyUsable(Message message, EmailHtmlSource? source) {
    if (message.hasCurrentEmailBodyProjection && message.hasRfc822BodyContent) {
      return true;
    }
    if (_emailContentHasSafePlainBody(message)) {
      return true;
    }
    final derivation = source?.cached;
    return derivation != null &&
        _emailHtmlDerivationHasRenderableContent(derivation);
  }

  bool _emailContentHasSafePlainBody(Message message) {
    final body = message.body?.trim();
    return body?.isNotEmpty == true &&
        !HtmlContentCodec.looksLikeCssBodyText(body!);
  }

  EmailHtmlSource? _emailHtmlSource(
    Message message, {
    EmailHtmlSource? previous,
  }) {
    final html = message.normalizedHtmlBody;
    if (html == null) return null;
    if (previous?.normalizedHtml == html) return previous;
    return EmailHtmlSource(html);
  }

  bool _emailContentRetryDeferred({
    required EmailContentJobKey key,
    required Message message,
    required EmailContentPreparationPriority priority,
  }) {
    final deferral = _emailContentRetryDeferrals[key];
    if (deferral == null) {
      return false;
    }
    if (priority == EmailContentPreparationPriority.manual) {
      _emailContentRetryDeferrals.remove(key);
      _scheduleEmailContentRetryTimer();
      return false;
    }
    final fingerprint = _emailContentRetryFingerprint(message);
    if (deferral.fingerprint != fingerprint) {
      _emailContentRetryDeferrals.remove(key);
      _scheduleEmailContentRetryTimer();
      return false;
    }
    if (!DateTime.timestamp().isBefore(deferral.nextRetryAt)) {
      return false;
    }
    _scheduleEmailContentRetryTimer();
    return true;
  }

  bool _emailContentTaskShowsLoadingIndicator({
    required EmailContentJobKey key,
    required Message message,
  }) {
    final deferral = _emailContentRetryDeferrals[key];
    return deferral == null ||
        deferral.fingerprint != _emailContentRetryFingerprint(message);
  }

  void _recordEmailContentPreparationSuccess(
    EmailContentJobKey key,
    Message message,
  ) {
    if (message.needsEmailTextSource) return;
    if (_emailContentRetryDeferrals.remove(key) != null) {
      _scheduleEmailContentRetryTimer();
    }
  }

  void _recordEmailContentPreparationFailure(
    EmailContentJobKey key,
    Message message,
  ) {
    final fingerprint = _emailContentRetryFingerprint(message);
    final previous = _emailContentRetryDeferrals[key];
    final failureCount = previous?.fingerprint == fingerprint
        ? previous!.failureCount + 1
        : 1;
    final delay = failureCount == 1
        ? _pendingEmailBodyDownloadTimeout
        : failureCount == 2
        ? _emailContentRetrySecondDelay
        : _emailContentRetryMaxDelay;
    _emailContentRetryDeferrals[key] = _EmailContentRetryDeferral(
      fingerprint: fingerprint,
      failureCount: failureCount,
      nextRetryAt: DateTime.timestamp().add(delay),
    );
    _scheduleEmailContentRetryTimer();
  }

  void _scheduleEmailContentRetryTimer() {
    _emailContentRetryTimer?.cancel();
    _emailContentRetryTimer = null;
    if (_emailContentRetryDeferrals.isEmpty) {
      return;
    }
    DateTime? nextRetryAt;
    for (final deferral in _emailContentRetryDeferrals.values) {
      if (nextRetryAt == null || deferral.nextRetryAt.isBefore(nextRetryAt)) {
        nextRetryAt = deferral.nextRetryAt;
      }
    }
    final delay = nextRetryAt!.difference(DateTime.timestamp());
    _emailContentRetryTimer = Timer(
      delay.isNegative ? Duration.zero : delay,
      _scheduleVisibleEmailContentPreparation,
    );
  }

  String _emailContentRetryFingerprint(Message message) {
    return jsonEncode(<String, Object?>{
      'messageId': message.stanzaID,
      'deltaAccountId': message.deltaAccountId,
      'deltaChatId': message.deltaChatId,
      'deltaMsgId': message.deltaMsgId,
      'body': message.body,
      'htmlBody': message.normalizedHtmlBody,
      'rfc822BodyStatus': message.rfc822BodyStatus.index,
      'pseudoMessageData': _stableJsonValue(message.pseudoMessageData),
    });
  }

  Object? _stableJsonValue(Object? value) {
    if (value is Map) {
      final sorted = SplayTreeMap<String, Object?>();
      for (final entry in value.entries) {
        sorted['${entry.key}'] = _stableJsonValue(entry.value);
      }
      return sorted;
    }
    if (value is Iterable && value is! String) {
      return value.map(_stableJsonValue).toList(growable: false);
    }
    return value;
  }

  bool _emailHtmlDerivationTaskContains(EmailContentJobKey key) {
    for (final task in _emailContentHtmlDerivationTasksByDigest.values) {
      if (task.messagesByKey.containsKey(key)) {
        return true;
      }
    }
    return false;
  }

  void _completeEmailContentPreparationWaiters(
    EmailContentJobKey key,
    bool result,
  ) {
    final waiters = _emailContentPreparationWaiters.remove(key);
    if (waiters == null) {
      return;
    }
    for (final waiter in waiters) {
      if (!waiter.isCompleted) {
        waiter.complete(result);
      }
    }
  }

  void _cancelUnwantedVisibleEmailContentTasks() {
    final desiredKeys = <EmailContentJobKey>{};
    for (final messagesByKey in _visibleEmailContentMessagesByChatJid.values) {
      desiredKeys.addAll(messagesByKey.keys);
    }
    for (final entry in _emailContentBodyTasksByKey.entries.toList(
      growable: false,
    )) {
      final key = entry.key;
      final task = entry.value;
      if (desiredKeys.contains(key) ||
          _emailContentPreparationWaiters.containsKey(key)) {
        continue;
      }
      _emailContentBodyPendingTasks.remove(task);
      _emailContentBodyTasksByKey.remove(key);
    }
    for (final task in _emailContentHtmlDerivationTasksByDigest.values.toList(
      growable: false,
    )) {
      task.messagesByKey.removeWhere(
        (key, _) =>
            !desiredKeys.contains(key) &&
            !_emailContentPreparationWaiters.containsKey(key),
      );
      if (task.messagesByKey.isEmpty &&
          identical(
            _emailContentHtmlDerivationTasksByDigest[task.digest],
            task,
          )) {
        _emailContentHtmlDerivationPendingTasks.remove(task);
        _emailContentHtmlDerivationTasksByDigest.remove(task.digest);
      }
    }
    _drainEmailContentPreparationQueues();
  }

  void _emitEmailContentPreparationSnapshot({bool force = false}) {
    final bodyKeys = Set<EmailContentJobKey>.unmodifiable(
      _emailContentBodyTasksByKey.keys,
    );
    final loadingIndicatorKeys = <EmailContentJobKey>{};
    for (final entry in _emailContentBodyTasksByKey.entries) {
      final task = entry.value;
      if (task.loadingIndicatorVisible &&
          _emailContentTaskShowsLoadingIndicator(
            key: entry.key,
            message: task.message,
          )) {
        loadingIndicatorKeys.add(entry.key);
      }
    }
    final htmlKeys = <EmailContentJobKey>{};
    for (final task in _emailContentHtmlDerivationTasksByDigest.values) {
      htmlKeys.addAll(task.messagesByKey.keys);
    }
    if (!force &&
        setEquals(
          bodyKeys,
          _contentPreparationSnapshot.activeBodyHydrationKeys,
        ) &&
        setEquals(
          htmlKeys,
          _contentPreparationSnapshot.activeHtmlDerivationKeys,
        ) &&
        setEquals(
          loadingIndicatorKeys,
          _contentPreparationSnapshot.activeLoadingIndicatorKeys,
        )) {
      return;
    }
    _contentPreparationRevision += 1;
    _contentPreparationSnapshot = EmailContentPreparationSnapshot(
      activeBodyHydrationKeys: bodyKeys,
      activeHtmlDerivationKeys: Set<EmailContentJobKey>.unmodifiable(htmlKeys),
      activeLoadingIndicatorKeys: Set<EmailContentJobKey>.unmodifiable(
        loadingIndicatorKeys,
      ),
      revision: _contentPreparationRevision,
    );
    _contentPreparationController.add(_contentPreparationSnapshot);
  }

  void _emitEmailOriginalContentSnapshot({bool force = false}) {
    final htmlByKey = Map<EmailContentJobKey, String>.unmodifiable(
      _emailOriginalHtmlByKey,
    );
    final loadingKeys = Set<EmailContentJobKey>.unmodifiable(
      _emailOriginalLoadingKeys,
    );
    final unavailableKeys = Set<EmailContentJobKey>.unmodifiable(
      _emailOriginalUnavailableKeys,
    );
    if (!force &&
        mapEquals(htmlByKey, _originalContentSnapshot.htmlByKey) &&
        setEquals(loadingKeys, _originalContentSnapshot.loadingKeys) &&
        setEquals(unavailableKeys, _originalContentSnapshot.unavailableKeys)) {
      return;
    }
    _originalContentRevision += 1;
    _originalContentSnapshot = EmailOriginalContentSnapshot(
      htmlByKey: htmlByKey,
      loadingKeys: loadingKeys,
      unavailableKeys: unavailableKeys,
      revision: _originalContentRevision,
    );
    _originalContentController.add(_originalContentSnapshot);
  }

  void _resetEmailOriginalContent() {
    _originalContentGeneration += 1;
    _emailOriginalHtmlByKey.clear();
    _emailOriginalLoadingKeys.clear();
    _emailOriginalUnavailableKeys.clear();
    _emitEmailOriginalContentSnapshot(force: true);
  }

  void _resetEmailContentPreparation() {
    _contentPreparationGeneration += 1;
    _visibleEmailContentMessagesByChatJid.clear();
    _emailContentBodyPendingTasks.clear();
    _emailContentBodyTasksByKey.clear();
    _emailContentBodyActiveCount = 0;
    _emailContentHtmlDerivationPendingTasks.clear();
    _emailContentHtmlDerivationTasksByDigest.clear();
    _emailContentHtmlDerivationActiveCount = 0;
    _emailContentRetryDeferrals.clear();
    _emailContentRetryTimer?.cancel();
    _emailContentRetryTimer = null;
    final waiters = _emailContentPreparationWaiters.values
        .expand((items) => items)
        .toList(growable: false);
    _emailContentPreparationWaiters.clear();
    for (final waiter in waiters) {
      if (!waiter.isCompleted) {
        waiter.complete(false);
      }
    }
    _emitEmailContentPreparationSnapshot(force: true);
  }

  Future<({bool completed, T? value})>
  _withPendingEmailBodyDownloadBudgetResult<T>(
    Future<T> Function() operation, {
    required DateTime? deadline,
    int? pendingHydrationGeneration,
    bool Function()? isCanceled,
  }) async {
    if (!_pendingEmailBodyHydrationCanContinue(
      deadline: deadline,
      pendingHydrationGeneration: pendingHydrationGeneration,
      isCanceled: isCanceled,
    )) {
      return (completed: false, value: null);
    }
    if (deadline == null) {
      try {
        final value = await operation();
        if (!_pendingEmailBodyHydrationCanContinue(
          deadline: deadline,
          pendingHydrationGeneration: pendingHydrationGeneration,
          isCanceled: isCanceled,
        )) {
          return (completed: false, value: null);
        }
        return (completed: true, value: value);
      } on Exception {
        if (!_pendingEmailBodyHydrationCanContinue(
          deadline: deadline,
          pendingHydrationGeneration: pendingHydrationGeneration,
          isCanceled: isCanceled,
        )) {
          return (completed: false, value: null);
        }
        rethrow;
      }
    }
    final remaining = deadline.difference(DateTime.timestamp());
    if (remaining <= Duration.zero) {
      return (completed: false, value: null);
    }
    final timeoutSentinel = Object();
    late final Object? value;
    try {
      value = await operation()
          .then<Object?>((value) => value)
          .timeout(remaining, onTimeout: () => timeoutSentinel);
    } on Exception {
      if (!_pendingEmailBodyHydrationCanContinue(
        deadline: deadline,
        pendingHydrationGeneration: pendingHydrationGeneration,
        isCanceled: isCanceled,
      )) {
        return (completed: false, value: null);
      }
      rethrow;
    }
    if (identical(value, timeoutSentinel)) {
      return (completed: false, value: null);
    }
    if (!_pendingEmailBodyHydrationCanContinue(
      deadline: deadline,
      pendingHydrationGeneration: pendingHydrationGeneration,
      isCanceled: isCanceled,
    )) {
      return (completed: false, value: null);
    }
    return (completed: true, value: value as T?);
  }

  bool _pendingEmailBodyHydrationCanContinue({
    required DateTime? deadline,
    required int? pendingHydrationGeneration,
    bool Function()? isCanceled,
  }) {
    if (pendingHydrationGeneration != null &&
        pendingHydrationGeneration != _contentPreparationGeneration) {
      return false;
    }
    if (isCanceled?.call() == true) {
      return false;
    }
    return deadline == null || DateTime.timestamp().isBefore(deadline);
  }

  Future<bool?> _downloadFullMessageWithPendingBudget({
    required int deltaMsgId,
    required int accountId,
    required DateTime? deadline,
    int? pendingHydrationGeneration,
    bool Function()? isCanceled,
  }) async {
    final result = await _withPendingEmailBodyDownloadBudgetResult(
      () => _transport.downloadFullMessage(deltaMsgId, accountId: accountId),
      deadline: deadline,
      pendingHydrationGeneration: pendingHydrationGeneration,
      isCanceled: isCanceled,
    );
    return result.completed ? result.value : null;
  }

  Future<bool> _waitForFullMessageMaterial(
    Message message, {
    required int accountId,
    required DateTime deadline,
  }) async {
    final deltaId = message.deltaMsgId;
    if (deltaId == null || deltaId <= _deltaMessageIdUnset) {
      return false;
    }
    while (DateTime.timestamp().isBefore(deadline)) {
      final currentResult = await _withPendingEmailBodyDownloadBudgetResult(
        () => _trackAppDatabaseOperation(() async {
          final db = await _databaseBuilder();
          final current = await db.getMessageByStanzaID(
            message.stanzaID,
            chatId: message.chatId,
          );
          if (current == null) {
            return false;
          }
          return _storedFullMessageMaterialAvailable(db, current);
        }),
        deadline: deadline,
      );
      if (currentResult.completed && currentResult.value == true) {
        return true;
      }
      final rfc822Body = await _withPendingEmailBodyDownloadBudgetResult(
        () => _transport.getMessageRfc822Body(deltaId, accountId: accountId),
        deadline: deadline,
      );
      if (!rfc822Body.completed) {
        return _storedFullMessageMaterialAvailableForMessage(message);
      }
      final body = rfc822Body.value;
      if (body != null && body.isAvailable) {
        final current = await _trackAppDatabaseOperation(() async {
          final db = await _databaseBuilder();
          return db.getMessageByStanzaID(
            message.stanzaID,
            chatId: message.chatId,
          );
        });
        final hydration = await hydrateStoredRfc822BodyContent(
          current ?? message,
          rfc822Body: body,
          deadline: deadline,
        );
        if (hydration.timedOut) {
          return _storedFullMessageMaterialAvailableForMessage(message);
        }
      }
      final currentAfterHydration =
          await _withPendingEmailBodyDownloadBudgetResult(
            () => _trackAppDatabaseOperation(() async {
              final db = await _databaseBuilder();
              final current = await db.getMessageByStanzaID(
                message.stanzaID,
                chatId: message.chatId,
              );
              if (current == null) {
                return false;
              }
              return _storedFullMessageMaterialAvailable(db, current);
            }),
            deadline: deadline,
          );
      if (currentAfterHydration.completed &&
          currentAfterHydration.value == true) {
        return true;
      }
      await Future<void>.delayed(_pendingEmailBodyDownloadPollInterval);
    }
    return _storedFullMessageMaterialAvailableForMessage(message);
  }

  Future<bool> _storedFullMessageMaterialAvailableForMessage(
    Message message,
  ) async {
    return _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      final current = await db.getMessageByStanzaID(
        message.stanzaID,
        chatId: message.chatId,
      );
      if (current == null) {
        return false;
      }
      return _storedFullMessageMaterialAvailable(db, current);
    });
  }

  Future<bool> _storedFullMessageMaterialAvailable(
    XmppDatabase db,
    Message message,
  ) async {
    if (!message.rfc822BodyStatus.isPendingDownload &&
        _emailContentBodyUsable(message, _emailHtmlSource(message))) {
      return true;
    }
    final metadataIds = <String>{};
    void addMetadataId(String? metadataId) {
      final trimmed = metadataId?.trim();
      if (trimmed != null && trimmed.isNotEmpty) {
        metadataIds.add(trimmed);
      }
    }

    addMetadataId(message.fileMetadataID);
    final messageId = message.stanzaID;
    if (messageId.isNotEmpty) {
      final attachments = await db.getMessageAttachments(
        messageId,
        chatId: message.chatId,
      );
      for (final attachment in attachments) {
        addMetadataId(attachment.fileMetadataId);
      }
    }
    if (metadataIds.isEmpty) {
      return false;
    }
    final metadataItems = await db.getFileMetadataForIds(metadataIds);
    for (final metadata in metadataItems) {
      if (await _fileMetadataHasLocalFile(metadata)) {
        return true;
      }
    }
    return false;
  }

  Future<bool> _fileMetadataHasLocalFile(FileMetadataData metadata) async {
    final path = metadata.path?.trim();
    if (path == null || path.isEmpty) {
      return false;
    }
    return File(path).exists();
  }

  Future<EmailFullMessageHydrationResult> downloadAndHydrateFullMessage(
    Message message, {
    DateTime? deadline,
    int? pendingHydrationGeneration,
    bool Function()? isCanceled,
  }) async {
    final deltaId = message.deltaMsgId;
    if (deltaId == null || deltaId <= _deltaMessageIdUnset) {
      return const EmailFullMessageHydrationResult(
        accepted: false,
        html: null,
        settled: false,
        timedOut: false,
        bodyAvailable: false,
      );
    }
    final readyResult = await _withPendingEmailBodyDownloadBudgetResult(
      () async {
        await _ensureReady();
        return true;
      },
      deadline: deadline,
      pendingHydrationGeneration: pendingHydrationGeneration,
      isCanceled: isCanceled,
    );
    if (!readyResult.completed) {
      return const EmailFullMessageHydrationResult(
        accepted: true,
        html: null,
        settled: false,
        timedOut: true,
        bodyAvailable: false,
      );
    }
    final accountResult = await _withPendingEmailBodyDownloadBudgetResult(
      () => _storedDeltaAccountIdForBodyHydration(
        message,
        deadline: deadline,
        pendingHydrationGeneration: pendingHydrationGeneration,
        isCanceled: isCanceled,
      ),
      deadline: deadline,
      pendingHydrationGeneration: pendingHydrationGeneration,
      isCanceled: isCanceled,
    );
    if (!accountResult.completed) {
      return const EmailFullMessageHydrationResult(
        accepted: true,
        html: null,
        settled: false,
        timedOut: true,
        bodyAvailable: false,
      );
    }
    final accountId = accountResult.value;
    if (accountId == null) {
      return const EmailFullMessageHydrationResult(
        accepted: false,
        html: null,
        settled: false,
        timedOut: false,
        bodyAvailable: false,
      );
    }
    final acceptedResult = await _downloadFullMessageWithPendingBudget(
      deltaMsgId: deltaId,
      accountId: accountId,
      deadline: deadline,
      pendingHydrationGeneration: pendingHydrationGeneration,
      isCanceled: isCanceled,
    );
    if (acceptedResult == false) {
      return const EmailFullMessageHydrationResult(
        accepted: false,
        html: null,
        settled: false,
        timedOut: false,
        bodyAvailable: false,
      );
    }
    if (acceptedResult == null) {
      return const EmailFullMessageHydrationResult(
        accepted: true,
        html: null,
        settled: false,
        timedOut: true,
        bodyAvailable: false,
      );
    }
    final rfc822Body = await _waitForMessageRfc822Body(
      deltaMsgId: deltaId,
      accountId: accountId,
      deadline: deadline,
      pendingHydrationGeneration: pendingHydrationGeneration,
      isCanceled: isCanceled,
    );
    final body = rfc822Body.body;
    if (body == null) {
      return EmailFullMessageHydrationResult(
        accepted: true,
        html: null,
        settled: false,
        timedOut: rfc822Body.timedOut,
        bodyAvailable: false,
      );
    }
    final hydration = await hydrateStoredRfc822BodyContent(
      message,
      rfc822Body: body,
      deadline: deadline,
      pendingHydrationGeneration: pendingHydrationGeneration,
      isCanceled: isCanceled,
    );
    return EmailFullMessageHydrationResult(
      accepted: true,
      html: hydration.html,
      settled: hydration.settled,
      timedOut: hydration.timedOut,
      bodyAvailable: true,
    );
  }

  Future<({DeltaMessageRfc822Body? body, bool timedOut})>
  _waitForMessageRfc822Body({
    required int deltaMsgId,
    required int accountId,
    DateTime? deadline,
    int? pendingHydrationGeneration,
    bool Function()? isCanceled,
  }) async {
    final effectiveDeadline =
        deadline ?? DateTime.timestamp().add(_pendingEmailBodyDownloadTimeout);
    while (true) {
      final rfc822Body = await _withPendingEmailBodyDownloadBudgetResult(
        () => _transport.getMessageRfc822Body(deltaMsgId, accountId: accountId),
        deadline: effectiveDeadline,
        pendingHydrationGeneration: pendingHydrationGeneration,
        isCanceled: isCanceled,
      );
      if (!rfc822Body.completed) {
        return (body: null, timedOut: true);
      }
      final body = rfc822Body.value;
      if (body != null && body.isAvailable) {
        return (body: body, timedOut: false);
      }
      if (!DateTime.timestamp().isBefore(effectiveDeadline)) {
        return (body: null, timedOut: true);
      }
      await Future<void>.delayed(_pendingEmailBodyDownloadPollInterval);
      if (!_pendingEmailBodyHydrationCanContinue(
        deadline: effectiveDeadline,
        pendingHydrationGeneration: pendingHydrationGeneration,
        isCanceled: isCanceled,
      )) {
        return (body: null, timedOut: true);
      }
    }
  }

  Future<bool> resendMessages({
    required String chatId,
    required List<Message> messages,
    EmailSubmissionSession? sendSession,
  }) async {
    final session = sendSession ?? _captureSubmissionSession();
    final operationEpoch = session.epoch;
    await _ensureReady();
    _requireCurrentSubmissionSession(session);
    final generation = session.generation;
    final principalAddress = _requiredPrincipalAddress();
    final chat = await _storedEmailOutboundChat(chatId: chatId);
    if (messages.any((message) => message.chatId != chat.chatId)) {
      throw StateError(
        'Email retry messages must belong to the selected chat.',
      );
    }
    final submissionSession = await _approveSubmission(
      session,
      chat.accountJid,
    );
    if (messages.isEmpty) return false;
    final account = await _accountBindingForChat(chat);
    final activeAccountIds = _usableDeltaAccountIds(
      await _transport.accountIds(),
    );
    final messageIds = <int>{};
    for (final message in messages) {
      if (message.deltaMsgId == null) {
        if (messages.length != 1) return false;
        final db = await _databaseBuilder();
        final stored = await db.getMessageByStanzaID(
          message.stanzaID,
          chatId: chat.chatId,
        );
        if (stored == null ||
            stored.deltaMsgId != null ||
            stored.error != MessageError.emailSendFailure ||
            stored.deltaAccountId != account.deltaAccountId ||
            !stored.isFromAccount(account.address)) {
          return false;
        }
        return _resendStoredOutgoingEmail(stored, chat, submissionSession);
      }
      final stored = await _resolveExactActiveStoredEmailMessage(
        message,
        activeAccountIds: activeAccountIds,
      );
      if (stored == null) return false;
      final messageId = stored.deltaMsgId;
      if (messageId == null) return false;
      final accountId = await _validatedActiveDeltaAccountIdForStoredMessage(
        stored,
        activeAccountIds: activeAccountIds,
      );
      if (accountId == null) return false;
      if (stored.chatId != chat.chatId ||
          accountId != account.deltaAccountId ||
          !stored.isFromAccount(account.address)) {
        throw StateError(
          'Email retry identity does not match its owning chat.',
        );
      }
      messageIds.add(messageId);
    }
    if (_blocksRuntimeReentry) throw const EmailServiceStoppingException();
    _requireCurrentSubmissionSession(submissionSession);
    final sent = await _transport.resendMessages(
      messageIds.toList(growable: false),
      accountId: account.deltaAccountId,
      authorizeSubmission: _submissionAuthorizer(
        session: submissionSession,
        principalAddress: principalAddress,
        senderAddress: account.address,
        accountId: account.deltaAccountId,
      ),
    );
    if (sent && generation == _credentialSession.generation) {
      if (operationEpoch != null) {
        await _acceptMessageRequestAfterSend?.call(chat.chatId, operationEpoch);
      }
      if (generation != _credentialSession.generation) return sent;
      _reportSuccessfulEmailSend(
        chat: chat,
        accountId: account.deltaAccountId,
        principalAddress: principalAddress,
      );
    }
    return sent;
  }

  Future<bool> _resendStoredOutgoingEmail(
    Message message,
    Chat chat,
    EmailSubmissionSession submissionSession,
  ) async {
    _validateOutgoingSubject(message.subject);
    final storedReply = message.storedEmailReply;
    final String? replyToRfc724Mid;
    if (storedReply != null) {
      replyToRfc724Mid = storedReply.messageId;
    } else if (message.replyStanzaId != null) {
      final source = await _storedReplySourceById(
        message.replyStanzaId!,
        chatId: chat.chatId,
      );
      _validateEmailReplyTarget(targetChat: chat, sourceChat: source.chat);
      replyToRfc724Mid = source.message.isEmailBacked
          ? _requiredEmailReplyWireId(source.message)
          : null;
    } else {
      replyToRfc724Mid = null;
    }
    final metadataId = message.fileMetadataID;
    if (metadataId == null) {
      final result = await _sendEmailText(
        submissionSession: submissionSession,
        targetChat: chat,
        body: message.plainText,
        htmlBody: message.normalizedHtmlBody,
        subject: message.subject,
        localQuoteReference: message.replyStanzaId,
        replyToRfc724Mid: replyToRfc724Mid,
        forwarded: message.isForwarded,
        forwardedFromJid: message.forwardedFromJid,
        forwardedOriginalSenderLabel: message.forwardedOriginalSenderLabel,
      );
      if (result case EmailSubmissionNotSubmitted(:final error)
          when error is EmailServiceExternalSendingUnavailableException ||
              error is EmailServiceStoppingException) {
        throw error;
      }
      return result is EmailSubmissionAccepted;
    }
    final db = await _databaseBuilder();
    final metadata = await db.getFileMetadata(metadataId);
    final path = metadata?.path;
    if (metadata == null || path == null || !await File(path).exists()) {
      throw const FileSystemException(
        'Stored email attachment is unavailable.',
      );
    }
    final attachment = EmailAttachment(
      path: path,
      fileName: metadata.filename,
      sizeBytes: await File(path).length(),
      mimeType: metadata.mimeType,
      width: metadata.width,
      height: metadata.height,
      caption: message.plainText,
    );
    final mimeType = metadata.mimeType;
    final contentType = mimeType == null ? null : ContentType.parse(mimeType);
    final rawMethod = contentType?.parameters['method'];
    CalendarMethod? calendarMethod;
    if (contentType?.mimeType == 'text/calendar' && rawMethod != null) {
      calendarMethod = CalendarMethod.fromIcsValue(rawMethod.toUpperCase());
      if (calendarMethod == null || !calendarMethod.isMeetingSchedulingMethod) {
        throw const FormatException('Stored calendar method is unsupported.');
      }
    }
    final result = await _sendEmailAttachment(
      submissionSession: submissionSession,
      targetChat: chat,
      effectiveAttachment: attachment,
      effectiveSubject: message.subject,
      effectiveHtmlCaption: message.normalizedHtmlBody,
      storedQuotedStanzaId: message.replyStanzaId,
      replyToRfc724Mid: replyToRfc724Mid,
      calendarMethod: calendarMethod,
      forwarded: message.isForwarded,
      forwardedFromJid: message.forwardedFromJid,
      forwardedOriginalSenderLabel: message.forwardedOriginalSenderLabel,
    );
    if (result case EmailSubmissionNotSubmitted(:final error)
        when error is EmailServiceExternalSendingUnavailableException ||
            error is EmailServiceStoppingException) {
      throw error;
    }
    return result is EmailSubmissionAccepted;
  }

  Future<EmailSubmissionResult> sendReply({
    required String chatId,
    required String body,
    required Message quotedMessage,
    String? subject,
    String? htmlBody,
    EmailSubmissionSession? sendSession,
  }) => _prepareSubmission(() async {
    final submissionSession = sendSession ?? _captureSubmissionSession();
    _validateOutgoingSubject(subject);
    if (kEnableDemoChats) {
      final chat = await _storedEmailChat(chatId: chatId);
      return EmailSubmissionAccepted(
        messageId: await _sendDemoEmailMessage(
          chat: chat,
          body: body,
          subject: subject,
          htmlBody: htmlBody,
          quotedStanzaId: quotedMessage.stanzaID,
        ),
      );
    }
    final source = await _storedReplySource(quotedMessage);
    final targetChat = await _storedEmailOutboundChat(chatId: chatId);
    await _validateStoredReplyTarget(targetChat, source);
    final storedQuotedMessage = source.message;
    final syntheticReply = _syntheticReplyEnvelope(
      storedQuotedMessage.isEmailBacked &&
              storedQuotedMessage.senderJid == quotedMessage.senderJid
          ? quotedMessage
          : storedQuotedMessage,
      body: body,
      subject: subject,
      htmlBody: htmlBody,
    );
    _requireCurrentSubmissionSession(submissionSession);
    return sendMessage(
      chatId: chatId,
      body: syntheticReply.body,
      subject: syntheticReply.subject,
      htmlBody: syntheticReply.htmlBody,
      quotedMessage: storedQuotedMessage,
      sendSession: submissionSession,
    );
  });

  Future<DeltaQuotedMessage?> getQuotedMessage(Message message) async {
    final deltaId = message.deltaMsgId;
    if (deltaId == null || !hasActiveSession) return null;
    await _ensureReady();
    final accountId = await _storedDeltaAccountIdForBodyHydration(message);
    if (accountId == null) {
      return null;
    }
    return _transport.getQuotedMessage(deltaId, accountId: accountId);
  }

  Future<String?> getMessageRawHeaders(int messageId, {int? accountId}) async {
    if (messageId <= _deltaMessageIdUnset) return null;
    await _ensureReady();
    final headers = await _transport.getMessageMimeHeaders(
      messageId,
      accountId: accountId,
    );
    return sanitizeRawEmailHeaders(headers);
  }

  Future<String?> getMessageRawHeadersForMessage(Message message) async {
    final deltaId = message.deltaMsgId;
    if (deltaId == null || deltaId <= _deltaMessageIdUnset) return null;
    await _ensureReady();
    final accountId = await _storedDeltaAccountIdForBodyHydration(message);
    if (accountId == null) {
      return null;
    }
    final headers = await _transport.getMessageMimeHeaders(
      deltaId,
      accountId: accountId,
    );
    return sanitizeRawEmailHeaders(headers);
  }

  Future<List<String>> replyAllAddressesForMessage(Message message) =>
      replyAddressesForMessage(message, replyAll: true);

  Future<List<String>> replyAddressesForMessage(
    Message message, {
    required bool replyAll,
    Chat? viewer,
  }) => _replyAddressesForMessage(
    message,
    replyAll: replyAll,
    viewer: viewer,
  ).timeout(const Duration(seconds: 15));

  Future<List<String>> _replyAddressesForMessage(
    Message message, {
    required bool replyAll,
    required Chat? viewer,
  }) async {
    final source = await _storedReplySource(message);
    if (!replyAll && viewer != null) {
      final peer = await _sharedSentRecipient(source, viewer);
      if (peer != null) return [peer];
    }
    final accountJid = validatedEmailAddress(source.chat.accountJid);
    if (accountJid == null) {
      throw const FormatException('Reply account is unavailable.');
    }
    final String? headers;
    final bool sentByAccount;
    final int accountId;
    try {
      await _ensureReady();
      final native = await _validatedActiveDeltaMessage(
        source.message,
        activeAccountIds: _usableDeltaAccountIds(await _transport.accountIds()),
      );
      if (native == null) {
        throw const FormatException('Reply source is unavailable.');
      }
      final nativeAccountJid = await _validatedDeltaAccountAddress(
        native.accountId,
      );
      if (!sameNormalizedAddressValue(accountJid, nativeAccountJid)) {
        throw const FormatException('Reply account does not own the message.');
      }
      sentByAccount = native.message.isOutgoing;
      accountId = native.accountId;
      headers = await _transport.getMessageReplyHeaders(
        native.message.id,
        accountId: native.accountId,
      );
    } on DeltaSafeException {
      throw const FormatException('Reply headers are unavailable.');
    } on EmailDeltaWorkerRuntimeException {
      throw const FormatException('Reply headers are unavailable.');
    } on EmailProvisioningException {
      throw const FormatException('Reply account is unavailable.');
    } on DeltaChatException {
      throw const FormatException('Reply headers are unavailable.');
    }
    if (headers == null) {
      throw const FormatException('Reply headers are unavailable.');
    }
    return resolveEmailReplyRecipients(
      headers: headers,
      replyAll: replyAll,
      sentByAccount: sentByAccount,
      accountJid: accountJid,
      copiedAliases:
          replyAll && !sentByAccount && source.chat.type == ChatType.chat
          ? await (await _databaseBuilder()).confirmedHistoryAliases(
              accountId,
              accountJid,
            )
          : const [],
    );
  }

  Future<String?> getMessageFullHtml(Message message) async {
    final result = await _getMessageFullHtmlWithBudget(message);
    return result.html;
  }

  Future<({String? html, bool definitive, bool timedOut})>
  _getMessageFullHtmlWithBudget(
    Message message, {
    DateTime? deadline,
    bool Function()? isCanceled,
  }) async {
    final deltaId = message.deltaMsgId;
    if (deltaId == null || deltaId <= _deltaMessageIdUnset) {
      return (html: null, definitive: false, timedOut: false);
    }
    final readyResult = await _withPendingEmailBodyDownloadBudgetResult(
      () async {
        await _ensureReady();
        return true;
      },
      deadline: deadline,
      isCanceled: isCanceled,
    );
    if (!readyResult.completed) {
      return (html: null, definitive: false, timedOut: true);
    }
    final accountResult = await _withPendingEmailBodyDownloadBudgetResult(
      () => _storedDeltaAccountIdForBodyHydration(
        message,
        deadline: deadline,
        isCanceled: isCanceled,
      ),
      deadline: deadline,
      isCanceled: isCanceled,
    );
    if (!accountResult.completed) {
      return (html: null, definitive: false, timedOut: true);
    }
    final accountId = accountResult.value;
    if (accountId == null) {
      return (html: null, definitive: false, timedOut: false);
    }
    final htmlResult = await _withPendingEmailBodyDownloadBudgetResult(
      () => _transport.getMessageFullHtml(deltaId, accountId: accountId),
      deadline: deadline,
      isCanceled: isCanceled,
    );
    if (!htmlResult.completed) {
      return (html: null, definitive: false, timedOut: true);
    }
    return (html: htmlResult.value, definitive: true, timedOut: false);
  }

  Future<int?> _validatedActiveDeltaAccountIdForStoredMessage(
    Message message, {
    required List<int> activeAccountIds,
  }) async => (await _validatedActiveDeltaMessage(
    message,
    activeAccountIds: activeAccountIds,
  ))?.accountId;

  Future<({int accountId, DeltaMessage message})?> _validatedActiveDeltaMessage(
    Message message, {
    required List<int> activeAccountIds,
    bool propagateLocatorFailure = false,
  }) async {
    final deltaId = message.deltaMsgId;
    if (deltaId == null || deltaId <= _deltaMessageIdUnset) {
      return null;
    }
    final storedAccountId = message.deltaAccountId;
    if (storedAccountId == null) {
      return null;
    }
    if (!activeAccountIds.contains(storedAccountId)) {
      return null;
    }
    final storedOrigin = normalizeEmailMessageId(message.originID);
    final candidate = await _loadDeltaMessageForStoredLocator(
      message: message,
      deltaAccountId: storedAccountId,
      propagateLocatorFailure: propagateLocatorFailure,
    );
    if (candidate == null || candidate.id != deltaId) {
      return null;
    }
    if (!_deltaMessageMatchesStoredChat(
      message: message,
      deltaMessage: candidate,
    )) {
      return null;
    }
    if (storedOrigin != null &&
        await _deltaMessageHasConflictingStoredOrigin(
          message: message,
          deltaAccountId: storedAccountId,
        )) {
      _log.fine(
        'Stored message ${message.stanzaID} origin does not match '
        'Delta account $storedAccountId.',
      );
      return null;
    }
    return (accountId: storedAccountId, message: candidate);
  }

  Future<int?> _storedDeltaAccountIdForBodyHydration(
    Message message, {
    DateTime? deadline,
    int? pendingHydrationGeneration,
    bool Function()? isCanceled,
  }) async {
    final deltaId = message.deltaMsgId;
    if (deltaId == null || deltaId <= _deltaMessageIdUnset) {
      return null;
    }
    final accountIds = _usableDeltaAccountIds(await _transport.accountIds());
    if (!_pendingEmailBodyHydrationCanContinue(
      deadline: deadline,
      pendingHydrationGeneration: pendingHydrationGeneration,
      isCanceled: isCanceled,
    )) {
      return null;
    }
    final accountId = await _validatedActiveDeltaAccountIdForStoredMessage(
      message,
      activeAccountIds: accountIds,
    );
    if (accountId == null) {
      return null;
    }
    return accountId;
  }

  Future<bool> _deltaMessageHasConflictingStoredOrigin({
    required Message message,
    required int deltaAccountId,
  }) async {
    final storedOrigin = normalizeEmailMessageId(message.originID);
    if (storedOrigin == null) {
      return false;
    }
    final deltaId = message.deltaMsgId;
    if (deltaId == null || deltaId <= _deltaMessageIdUnset) {
      return false;
    }
    final candidateOrigin = await _resolveDeltaMessageOriginId(
      deltaMsgId: deltaId,
      deltaAccountId: deltaAccountId,
    );
    return candidateOrigin != null && candidateOrigin != storedOrigin;
  }

  Future<DeltaMessage?> _loadDeltaMessageForStoredLocator({
    required Message message,
    required int deltaAccountId,
    bool propagateLocatorFailure = false,
  }) async {
    final deltaId = message.deltaMsgId;
    if (deltaId == null || deltaId <= _deltaMessageIdUnset) {
      return null;
    }
    try {
      return await _transport.getMessage(deltaId, accountId: deltaAccountId);
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      if (propagateLocatorFailure) rethrow;
      _log.fine('Failed to validate Delta message locator.', error, stackTrace);
      return null;
    } on DeltaSafeException catch (error, stackTrace) {
      if (propagateLocatorFailure) rethrow;
      _log.fine('Failed to validate Delta message locator.', error, stackTrace);
      return null;
    } on TimeoutException catch (error, stackTrace) {
      if (propagateLocatorFailure) rethrow;
      _log.fine(
        'Timed out validating Delta message locator.',
        error,
        stackTrace,
      );
      return null;
    }
  }

  bool _deltaMessageMatchesStoredChat({
    required Message message,
    required DeltaMessage deltaMessage,
  }) {
    final deltaChatId = message.deltaChatId;
    return deltaChatId != null &&
        deltaChatId > DeltaChatId.lastSpecial &&
        deltaMessage.chatId == deltaChatId;
  }

  Future<String?> _resolveDeltaMessageOriginId({
    required int deltaMsgId,
    required int deltaAccountId,
  }) async {
    final rfc724Mid = normalizeEmailMessageId(
      await _readDeltaMessageOriginData(
        deltaMsgId: deltaMsgId,
        deltaAccountId: deltaAccountId,
        source: 'RFC724 Message-ID',
        read: () => _transport.getMessageRfc724Mid(
          deltaMsgId,
          accountId: deltaAccountId,
        ),
      ),
    );
    if (rfc724Mid != null) {
      return rfc724Mid;
    }
    final infoMessageId = parseDeltaMessageInfoMessageId(
      await _readDeltaMessageOriginData(
        deltaMsgId: deltaMsgId,
        deltaAccountId: deltaAccountId,
        source: 'message info',
        read: () =>
            _transport.getMessageInfo(deltaMsgId, accountId: deltaAccountId),
      ),
    );
    if (infoMessageId != null) {
      return infoMessageId;
    }
    return parseEmailMessageId(
      await _readDeltaMessageOriginData(
        deltaMsgId: deltaMsgId,
        deltaAccountId: deltaAccountId,
        source: 'MIME headers',
        read: () => _transport.getMessageMimeHeaders(
          deltaMsgId,
          accountId: deltaAccountId,
        ),
      ),
    );
  }

  Future<String?> _readDeltaMessageOriginData({
    required int deltaMsgId,
    required int deltaAccountId,
    required String source,
    required Future<String?> Function() read,
  }) async {
    try {
      return await read();
    } on EmailDeltaWorkerRuntimeException catch (error, stackTrace) {
      _log.fine(
        'Failed to load Delta $source for message $deltaMsgId '
        'on account $deltaAccountId.',
        error,
        stackTrace,
      );
      return null;
    } on DeltaSafeException catch (error, stackTrace) {
      _log.fine(
        'Failed to load Delta $source for message $deltaMsgId '
        'on account $deltaAccountId.',
        error,
        stackTrace,
      );
      return null;
    } on TimeoutException catch (error, stackTrace) {
      _log.fine(
        'Timed out loading Delta $source for message $deltaMsgId '
        'on account $deltaAccountId.',
        error,
        stackTrace,
      );
      return null;
    }
  }

  Future<bool> prepareProviderSpamMessage({
    required String chatId,
    required String stanzaId,
  }) async {
    if (!_canProcessDeltaWork) throw const EmailServiceStoppingException();
    final epoch = _deltaOperationQueueEpoch;
    final message = await _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      return db.getMessageByStanzaID(stanzaId, chatId: chatId);
    });
    if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) {
      throw const EmailServiceStoppingException();
    }
    if (message == null || !message.providerSpam) return false;
    return requestEmailContentPreparation(
      message,
      priority: EmailContentPreparationPriority.manual,
    );
  }

  Future<void> markProviderSpamRead({
    required String chatId,
    required String stanzaId,
  }) {
    if (!_canProcessDeltaWork) throw const EmailServiceStoppingException();
    final epoch = _deltaOperationQueueEpoch;
    return _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      final message = await db.getMessageByStanzaID(stanzaId, chatId: chatId);
      if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) {
        throw const EmailServiceStoppingException();
      }
      if (message == null || !message.providerSpam) return;
      final originId = genuineEmailMessageId(message.originID);
      final messages = originId == null
          ? [message]
          : (await db.getEmailMessagesByRfcGroup(
              chatId: chatId,
              originID: originId,
            )).where(message.hasSameEmailRfcGroup).toList(growable: false);
      if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) {
        throw const EmailServiceStoppingException();
      }
      for (final part in messages) {
        await db.markMessageDisplayed(part.stanzaID, chatId: chatId);
      }
      if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) {
        throw const EmailServiceStoppingException();
      }
      await syncSeenMessages(
        messages
            .map((part) => part.copyWith(displayed: true))
            .toList(growable: false),
        sendReadReceipts: false,
        chatJidScope: chatId,
      );
    });
  }

  Future<void> _observeProviderSpamMoves() {
    final starting = _providerSpamMoveObserverStart;
    if (starting != null) return starting;
    if (_providerSpamMoveSubscription != null) return Future<void>.value();
    final epoch = _deltaOperationQueueEpoch;
    late final Future<void> operation;
    operation = () async {
      final ready = Completer<void>();
      try {
        final db = await _databaseBuilder();
        if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) return;
        _providerSpamMoveObserverReady = ready;
        _providerSpamMoveSubscription = db
            .watchPendingProviderSpamMoves()
            .asyncMap(
              (messages) => _trackAppDatabaseOperation(
                () => _providerSpamMovesUpdated(db, messages, epoch),
              ),
            )
            .listen(
              (_) {
                if (!ready.isCompleted) ready.complete();
              },
              onError: (Object error, StackTrace stack) {
                if (!ready.isCompleted) {
                  ready.completeError(error, stack);
                } else {
                  Error.throwWithStackTrace(error, stack);
                }
              },
            );
        await ready.future;
      } finally {
        if (identical(_providerSpamMoveObserverReady, ready)) {
          _providerSpamMoveObserverReady = null;
        }
        if (identical(_providerSpamMoveObserverStart, operation)) {
          _providerSpamMoveObserverStart = null;
        }
      }
    }();
    _providerSpamMoveObserverStart = operation;
    return operation;
  }

  Object _providerSpamMoveKey(Message message) {
    final accountId = message.deltaAccountId;
    final messageId = message.deltaMsgId;
    if (accountId == null || messageId == null || message.chatId.isEmpty) {
      throw StateError('Provider move has no exact native owner.');
    }
    final group = message.emailRfcGroupKey;
    if (group != null) return (accountId: accountId, group: group);
    return (accountId: accountId, chatId: message.chatId, messageId: messageId);
  }

  Future<void> _providerSpamMovesUpdated(
    XmppDatabase db,
    List<Message> messages,
    int epoch,
  ) async {
    if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) return;
    final next = <Object, List<Message>>{};
    for (final message in messages) {
      next.putIfAbsent(_providerSpamMoveKey(message), () => []).add(message);
    }
    final previous = _pendingProviderSpamMoves;
    _pendingProviderSpamMoves = {...previous, ...next};
    for (final entry in next.entries) {
      if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) return;
      final parts = entry.value;
      final spam = parts.first.providerSpamMoveTarget;
      if (spam == null ||
          parts.any((part) => part.providerSpamMoveTarget != spam)) {
        continue;
      }
      final old = previous[entry.key];
      final failed = parts.any((part) => part.providerSpamMoveFailed);
      if (old != null &&
          old.first.providerSpamMoveTarget == spam &&
          old.any((part) => part.providerSpamMoveFailed) == failed) {
        continue;
      }
      _publishProviderSpamMove(
        ProviderSpamMoveUpdate(
          message: parts.first,
          spam: spam,
          phase: failed
              ? ProviderSpamMovePhase.failed
              : ProviderSpamMovePhase.queued,
        ),
      );
    }
    for (final entry in previous.entries) {
      if (next.containsKey(entry.key)) continue;
      if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) return;
      final selected = entry.value.first;
      final spam = selected.providerSpamMoveTarget;
      if (spam == null) continue;
      await _confirmProviderSpamMove(db, selected, spam, epoch);
    }
  }

  void _publishProviderSpamMove(ProviderSpamMoveUpdate update) {
    final key = _providerSpamMoveKey(update.message);
    final previous = _providerSpamMoveUpdates[key];
    if (previous?.phase == update.phase && previous?.spam == update.spam) {
      return;
    }
    _providerSpamMoveUpdates.remove(key);
    _providerSpamMoveUpdates[key] = (spam: update.spam, phase: update.phase);
    if (_providerSpamMoveUpdates.length > 128) {
      _providerSpamMoveUpdates.remove(_providerSpamMoveUpdates.keys.first);
    }
    _providerSpamMoveController.add(update);
  }

  Future<void> _confirmProviderSpamMove(
    XmppDatabase db,
    Message selected,
    bool spam,
    int epoch,
  ) async {
    if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) return;
    final key = _providerSpamMoveKey(selected);
    final pending = _pendingProviderSpamMoves[key];
    final stored = await db.getMessageByStanzaID(
      selected.stanzaID,
      chatId: selected.chatId,
    );
    if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) return;
    if (!identical(pending, _pendingProviderSpamMoves[key])) return;
    if (stored == null ||
        stored.deltaAccountId != selected.deltaAccountId ||
        stored.deltaMsgId != selected.deltaMsgId) {
      _pendingProviderSpamMoves.remove(key);
      return;
    }
    final List<Message> parts;
    if (stored.emailRfcGroupKey == null) {
      parts = [stored];
    } else {
      final originId = stored.originID;
      if (originId == null) throw StateError('Email group has no message ID.');
      parts =
          (await db.getEmailMessagesByRfcGroup(
                chatId: stored.chatId,
                originID: originId,
              ))
              .where(
                (part) =>
                    stored.hasSameEmailRfcGroup(part) &&
                    part.deltaAccountId == stored.deltaAccountId,
              )
              .toList();
    }
    if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) return;
    if (!identical(pending, _pendingProviderSpamMoves[key])) return;
    if (parts.any(
      (part) =>
          part.providerSpamMoveFailed && part.providerSpamMoveTarget == spam,
    )) {
      _publishProviderSpamMove(
        ProviderSpamMoveUpdate(
          message: stored,
          spam: spam,
          phase: ProviderSpamMovePhase.failed,
        ),
      );
      return;
    }
    if (parts.isEmpty ||
        parts.any(
          (part) =>
              part.providerSpamMoveTarget != null ||
              part.providerSpamMoveFailed ||
              part.providerSpam != spam,
        )) {
      return;
    }
    _pendingProviderSpamMoves.remove(key);
    _publishProviderSpamMove(
      ProviderSpamMoveUpdate(
        message: stored,
        spam: spam,
        phase: ProviderSpamMovePhase.confirmed,
      ),
    );
  }

  Future<void> setProviderMessageSpam({
    required String chatId,
    required String stanzaId,
    required bool spam,
  }) {
    if (!_canProcessDeltaWork) throw const EmailServiceStoppingException();
    final epoch = _deltaOperationQueueEpoch;
    return _trackAppDatabaseOperation(() async {
      final db = await _databaseBuilder();
      final message = await db.getMessageByStanzaID(stanzaId, chatId: chatId);
      if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) {
        throw const EmailServiceStoppingException();
      }
      if (message == null ||
          message.chatId != chatId ||
          message.deltaAccountId == null ||
          message.deltaMsgId == null) {
        throw DeltaOperationException('Email message is unavailable');
      }
      final activeAccountIds = _usableDeltaAccountIds(
        await _transport.accountIds(),
      );
      final stored = await _resolveExactActiveStoredEmailMessage(
        message,
        activeAccountIds: activeAccountIds,
      );
      if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) {
        throw const EmailServiceStoppingException();
      }
      if (stored == null) {
        throw DeltaOperationException('Email message is unavailable');
      }
      final accountId = await _validatedActiveDeltaAccountIdForStoredMessage(
        stored,
        activeAccountIds: activeAccountIds,
      );
      if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) {
        throw const EmailServiceStoppingException();
      }
      final messageId = stored.deltaMsgId;
      if (accountId == null || messageId == null) {
        throw DeltaOperationException('Email message is unavailable');
      }
      await _observeProviderSpamMoves();
      if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) {
        throw const EmailServiceStoppingException();
      }
      final moveKey = _providerSpamMoveKey(stored);
      final previousUpdate = _providerSpamMoveUpdates[moveKey];
      await _guardDeltaOperation(
        operation: 'queue provider spam move',
        body: () => _transport.queueProviderSpamMove(
          messageId,
          accountId: accountId,
          spam: spam,
        ),
      );
      if (epoch != _deltaOperationQueueEpoch || !_canProcessDeltaWork) {
        throw const EmailServiceStoppingException();
      }
      if (_providerSpamMoveUpdates[moveKey] == previousUpdate) {
        _pendingProviderSpamMoves[moveKey] = [
          stored.copyWith(providerSpamMoveTarget: spam),
        ];
        _publishProviderSpamMove(
          ProviderSpamMoveUpdate(
            message: stored,
            spam: spam,
            phase: ProviderSpamMovePhase.queued,
          ),
        );
      }
      await _deltaConsumerForAccount(accountId).hydrateMessage(messageId);
      await _confirmProviderSpamMove(db, stored, spam, epoch);
    });
  }

  Future<DeltaMessageRfc822Body?> getMessageRfc822Body(Message message) async {
    final deltaId = message.deltaMsgId;
    if (deltaId == null || deltaId <= _deltaMessageIdUnset) return null;
    await _ensureReady();
    final accountId = await _storedDeltaAccountIdForBodyHydration(message);
    if (accountId == null) {
      return null;
    }
    return _transport.getMessageRfc822Body(deltaId, accountId: accountId);
  }

  Future<Message?> _resolveOriginalEmailPart(
    Message message, {
    required List<int> activeAccountIds,
    Message? original,
  }) async {
    final key = _emailContentJobKey(message);
    if (key == null) return null;
    if (original != null && message.stanzaID == original.stanzaID) {
      return message.chatId == original.chatId &&
              _emailContentJobKey(original) == key
          ? original
          : null;
    }
    if (original != null && !original.hasSameStoredEmailParts(message)) {
      return null;
    }
    final stored = await _resolveExactActiveStoredEmailMessage(
      message,
      activeAccountIds: activeAccountIds,
    );
    if (stored == null || _emailContentJobKey(stored) != key) return null;
    if (original != null && !original.hasSameStoredEmailParts(stored)) {
      return null;
    }
    return stored;
  }

  Future<bool> downloadOriginalEmailParts(EmailMessageView view) async {
    if (!isRunning || view.chat.isDetachedArchive) return false;
    final accounts = _usableDeltaAccountIds(await _transport.accountIds());
    final original = await _resolveOriginalEmailPart(
      view.message,
      activeAccountIds: accounts,
    );
    if (original == null) return false;
    final account = await _validatedActiveDeltaAccountIdForStoredMessage(
      original,
      activeAccountIds: accounts,
    );
    if (account == null) return false;
    for (final part in view.partsNeedingContentDownload) {
      final stored = await _resolveOriginalEmailPart(
        part,
        activeAccountIds: accounts,
        original: original,
      );
      if (stored == null) return false;
      if (!await _prepareResolvedEmailContent(
        stored,
        priority: EmailContentPreparationPriority.manual,
      )) {
        return false;
      }
    }
    return true;
  }

  Future<DeltaMessageRfc822Body?> readOriginalEmailBody(
    EmailMessageView view,
  ) async {
    if (!isRunning) return null;
    final accounts = _usableDeltaAccountIds(await _transport.accountIds());
    final original = await _resolveOriginalEmailPart(
      view.message,
      activeAccountIds: accounts,
    );
    if (original == null) return null;

    DeltaMessageRfc822Body? selectedBody;
    for (final part in [
      original,
      ...view.parts.where((part) => part.stanzaID != original.stanzaID),
    ]) {
      final stored = await _resolveOriginalEmailPart(
        part,
        activeAccountIds: accounts,
        original: original,
      );
      final deltaId = stored?.deltaMsgId;
      if (stored == null || deltaId == null) continue;
      final validated = await _validatedActiveDeltaMessage(
        stored,
        activeAccountIds: accounts,
        propagateLocatorFailure: true,
      );
      if (validated == null) continue;
      final body = await _transport.getMessageRfc822Body(
        deltaId,
        accountId: validated.accountId,
      );
      if (body == null || !body.hasBody) continue;
      if (body.isOriginalEnvelope) return body;
      if (stored.stanzaID == original.stanzaID) selectedBody = body;
    }
    return selectedBody;
  }

  Future<String?> getMessageSenderAddress(Message message) async {
    final deltaId = message.deltaMsgId;
    if (deltaId == null || deltaId <= _deltaMessageIdUnset) {
      return null;
    }
    await _ensureReady();
    final accountId = await _storedDeltaAccountIdForBodyHydration(message);
    if (accountId == null) {
      return null;
    }
    final deltaMessage = await _loadDeltaMessageForStoredLocator(
      message: message,
      deltaAccountId: accountId,
    );
    if (deltaMessage == null ||
        !_deltaMessageMatchesStoredChat(
          message: message,
          deltaMessage: deltaMessage,
        )) {
      return null;
    }
    final senderAddress = normalizedAddressValue(deltaMessage.senderAddress);
    final storedSenderAddress = normalizedAddressValue(message.senderJid);
    if (senderAddress == null ||
        storedSenderAddress == null ||
        !sameNormalizedAddressValue(senderAddress, storedSenderAddress)) {
      return null;
    }
    return storedSenderAddress;
  }

  Future<({String? html, bool settled, bool timedOut})>
  hydrateStoredRfc822BodyContent(
    Message message, {
    DeltaMessageRfc822Body? rfc822Body,
    DateTime? deadline,
    int? pendingHydrationGeneration,
    bool Function()? isCanceled,
  }) async {
    final deltaId = message.deltaMsgId;
    if (deltaId == null || deltaId <= _deltaMessageIdUnset) {
      return (html: null, settled: false, timedOut: false);
    }
    if (message.hasCurrentRfc822BodyContent &&
        (!message.needsEmailTextSource || !_acceptsRuntimeWork)) {
      return (html: message.normalizedHtmlBody, settled: true, timedOut: false);
    }
    if (message.rfc822BodyContentUnavailable &&
        message.hasCurrentEmailBodyProjection &&
        rfc822Body?.isAvailable != true) {
      return (html: null, settled: true, timedOut: false);
    }
    final traceId = _nextTraceId('email.rfc822BodyHydration');
    final watch = Stopwatch()..start();
    _traceEmailOperation(
      'email.rfc822BodyHydration',
      'start',
      id: traceId,
      fields: <String, Object?>{
        'deltaMsgId': deltaId,
        'storedAccountId': message.deltaAccountId,
      },
    );
    final readyResult = await _withPendingEmailBodyDownloadBudgetResult(
      () async {
        await _ensureReady();
        return true;
      },
      deadline: deadline,
      pendingHydrationGeneration: pendingHydrationGeneration,
      isCanceled: isCanceled,
    );
    if (!readyResult.completed) {
      _traceEmailOperation(
        'email.rfc822BodyHydration',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'result': 'timeoutBeforeReady',
          'elapsedMs': watch.elapsedMilliseconds,
        },
      );
      return (html: null, settled: false, timedOut: true);
    }
    final accountResult = await _withPendingEmailBodyDownloadBudgetResult(
      () => _storedDeltaAccountIdForBodyHydration(
        message,
        deadline: deadline,
        pendingHydrationGeneration: pendingHydrationGeneration,
        isCanceled: isCanceled,
      ),
      deadline: deadline,
      pendingHydrationGeneration: pendingHydrationGeneration,
      isCanceled: isCanceled,
    );
    if (!accountResult.completed) {
      _traceEmailOperation(
        'email.rfc822BodyHydration',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'result': 'timeoutBeforeAccount',
          'elapsedMs': watch.elapsedMilliseconds,
        },
      );
      return (html: null, settled: false, timedOut: true);
    }
    final accountId = accountResult.value;
    if (accountId == null) {
      _traceEmailOperation(
        'email.rfc822BodyHydration',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'result': 'missingAccount',
          'elapsedMs': watch.elapsedMilliseconds,
        },
      );
      return (html: null, settled: false, timedOut: false);
    }
    final resolvedRfc822BodyResult = rfc822Body == null
        ? await _withPendingEmailBodyDownloadBudgetResult(
            () =>
                _transport.getMessageRfc822Body(deltaId, accountId: accountId),
            deadline: deadline,
            pendingHydrationGeneration: pendingHydrationGeneration,
            isCanceled: isCanceled,
          )
        : (completed: true, value: rfc822Body);
    if (!resolvedRfc822BodyResult.completed) {
      _traceEmailOperation(
        'email.rfc822BodyHydration',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'result': 'timeoutBeforeBody',
          'accountId': accountId,
          'elapsedMs': watch.elapsedMilliseconds,
        },
      );
      return (html: null, settled: false, timedOut: true);
    }
    final resolvedRfc822Body = resolvedRfc822BodyResult.value;
    if (resolvedRfc822Body == null || !resolvedRfc822Body.isAvailable) {
      if (message.rfc822BodyStatus.isPendingDownload) {
        _traceEmailOperation(
          'email.rfc822BodyHydration',
          'end',
          id: traceId,
          fields: <String, Object?>{
            'result': 'pendingBodyUnavailable',
            'accountId': accountId,
            'elapsedMs': watch.elapsedMilliseconds,
          },
        );
        return (html: null, settled: false, timedOut: false);
      }
    }
    var result = 'missingStoredMessage';
    var settled = false;
    String? hydratedHtml;
    final currentResult = await _withPendingEmailBodyDownloadBudgetResult(
      () async {
        if (!message.needsEmailTextSource ||
            !message.hasCurrentRfc822BodyContent) {
          final db = await _databaseBuilder();
          return db.getMessageByStanzaID(
            message.stanzaID,
            chatId: message.chatId,
          );
        }
        return _trackAppDatabaseOperation(() async {
          final db = await _databaseBuilder();
          return db.transaction(() async {
            final current = await db.getMessageByStanzaID(
              message.stanzaID,
              chatId: message.chatId,
            );
            if (current == null ||
                current.deltaAccountId != accountId ||
                current.deltaChatId != message.deltaChatId ||
                current.deltaMsgId != deltaId ||
                current.originID != message.originID) {
              return null;
            }
            if (!current.hasCurrentRfc822BodyContent ||
                !current.needsEmailTextSource) {
              return current;
            }
            final mime = resolvedRfc822Body;
            final plain = mime?.displayPlainBody;
            final recovered = current.copyWith(
              htmlBody:
                  current.htmlBody == null &&
                      plain == null &&
                      isMessageHtmlWithinLimit(mime?.htmlBody)
                  ? HtmlContentCodec.normalizeHtml(mime?.htmlBody)
                  : current.htmlBody,
              pseudoMessageData: {
                ...?current.pseudoMessageData,
                ...(mime != null && mime.isAvailable
                    ? mime.textSourceData(plain, storedBody: current.body)
                    : EmailTextSource.unknown.data()),
              },
            );
            if (!_pendingEmailBodyHydrationCanContinue(
              deadline: deadline,
              pendingHydrationGeneration: pendingHydrationGeneration,
              isCanceled: isCanceled,
            )) {
              return null;
            }
            await db.updateMessage(recovered);
            return recovered;
          });
        });
      },
      deadline: deadline,
      pendingHydrationGeneration: pendingHydrationGeneration,
      isCanceled: isCanceled,
    );
    if (!currentResult.completed) {
      _traceEmailOperation(
        'email.rfc822BodyHydration',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'result': 'timeoutBeforeRead',
          'accountId': accountId,
          'elapsedMs': watch.elapsedMilliseconds,
        },
      );
      return (html: null, settled: false, timedOut: true);
    }
    final current = currentResult.value;
    if (current == null) {
      _traceEmailOperation(
        'email.rfc822BodyHydration',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'result': result,
          'accountId': accountId,
          'elapsedMs': watch.elapsedMilliseconds,
        },
      );
      return (html: null, settled: false, timedOut: false);
    }
    if (current.hasRfc822BodyContent && current.hasCurrentEmailBodyProjection) {
      _traceEmailOperation(
        'email.rfc822BodyHydration',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'result': 'alreadyStored',
          'accountId': accountId,
          'elapsedMs': watch.elapsedMilliseconds,
        },
      );
      return (html: current.normalizedHtmlBody, settled: true, timedOut: false);
    }
    if (current.rfc822BodyContentUnavailable &&
        current.hasCurrentEmailBodyProjection &&
        rfc822Body?.isAvailable != true) {
      _traceEmailOperation(
        'email.rfc822BodyHydration',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'result': 'alreadyUnavailable',
          'accountId': accountId,
          'elapsedMs': watch.elapsedMilliseconds,
        },
      );
      return (html: null, settled: true, timedOut: false);
    }
    final prepared = await _messageWithRfc822BodyContent(
      message: current,
      rfc822Body: resolvedRfc822Body,
      deadline: deadline,
      pendingHydrationGeneration: pendingHydrationGeneration,
    );
    if (prepared.timedOut) {
      _traceEmailOperation(
        'email.rfc822BodyHydration',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'result': 'timeoutBeforeDerivation',
          'accountId': accountId,
          'elapsedMs': watch.elapsedMilliseconds,
        },
      );
      return (html: null, settled: false, timedOut: true);
    }
    if (!_pendingEmailBodyHydrationCanContinue(
      deadline: deadline,
      pendingHydrationGeneration: pendingHydrationGeneration,
      isCanceled: isCanceled,
    )) {
      _traceEmailOperation(
        'email.rfc822BodyHydration',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'result': 'timeoutBeforeWrite',
          'accountId': accountId,
          'elapsedMs': watch.elapsedMilliseconds,
        },
      );
      return (html: null, settled: false, timedOut: true);
    }
    final writeResult = await _withPendingEmailBodyDownloadBudgetResult(
      () => _trackAppDatabaseOperation(() async {
        final db = await _databaseBuilder();
        if (!_pendingEmailBodyHydrationCanContinue(
          deadline: deadline,
          pendingHydrationGeneration: pendingHydrationGeneration,
          isCanceled: isCanceled,
        )) {
          return false;
        }
        final updated = await _reconcileEmailBodyLinkMedia(
          db,
          prepared.message,
          prepared.linkMediaAction,
          accountId: accountId,
          deltaId: deltaId,
        );
        await db.updateMessage(updated);
        if (!_pendingEmailBodyHydrationCanContinue(
          deadline: deadline,
          pendingHydrationGeneration: pendingHydrationGeneration,
          isCanceled: isCanceled,
        )) {
          return false;
        }
        await db.repairChatSummaryFromMessages(updated.chatId);
        settled =
            updated.hasRfc822BodyContent ||
            updated.rfc822BodyContentUnavailable;
        hydratedHtml = updated.hasRfc822BodyContent
            ? updated.normalizedHtmlBody
            : null;
        result = updated.hasRfc822BodyContent
            ? 'stored'
            : updated.rfc822BodyContentUnavailable
            ? 'unavailable'
            : 'missingBody';
        return true;
      }),
      deadline: deadline,
      pendingHydrationGeneration: pendingHydrationGeneration,
      isCanceled: isCanceled,
    );
    if (!writeResult.completed || writeResult.value != true) {
      _traceEmailOperation(
        'email.rfc822BodyHydration',
        'end',
        id: traceId,
        fields: <String, Object?>{
          'result': 'timeoutDuringWrite',
          'accountId': accountId,
          'elapsedMs': watch.elapsedMilliseconds,
        },
      );
      return (html: null, settled: false, timedOut: true);
    }
    _traceEmailOperation(
      'email.rfc822BodyHydration',
      'end',
      id: traceId,
      fields: <String, Object?>{
        'result': result,
        'accountId': accountId,
        'hasPlainText':
            resolvedRfc822Body?.plainText?.trim().isNotEmpty == true,
        'hasHtml': resolvedRfc822Body?.htmlBody?.trim().isNotEmpty == true,
        'elapsedMs': watch.elapsedMilliseconds,
      },
    );
    return (html: hydratedHtml, settled: settled, timedOut: false);
  }

  Future<
    ({
      Message message,
      bool timedOut,
      _EmailLinkMediaMetadataHydrationAction linkMediaAction,
    })
  >
  _messageWithRfc822BodyContent({
    required Message message,
    required DeltaMessageRfc822Body? rfc822Body,
    DateTime? deadline,
    int? pendingHydrationGeneration,
  }) async {
    if (rfc822Body == null || !rfc822Body.isAvailable) {
      return (
        message: message.copyWith(
          rfc822BodyStatus: message.hasRfc822BodyContent
              ? message.rfc822BodyStatus
              : EmailRfc822BodyStatus.unavailable,
          pseudoMessageData:
              message.pseudoMessageDataWithoutEmailBodyProjection,
        ),
        timedOut: false,
        linkMediaAction:
            _EmailLinkMediaMetadataHydrationAction.preserveExisting,
      );
    }
    if (rfc822Body.exceedsStoredTextLimit) {
      return (
        message: message.withOversizedEmailBody(
          rfc822Body.plainText,
          rfc822Body.htmlBody,
        ),
        timedOut: false,
        linkMediaAction:
            _EmailLinkMediaMetadataHydrationAction.preserveExisting,
      );
    }
    final projected = rfc822Body.projectEmptyOrQuotedAttachmentBody(message);
    if (projected != null) {
      return (
        message: projected,
        timedOut: false,
        linkMediaAction:
            _EmailLinkMediaMetadataHydrationAction.syncFromMessageBody,
      );
    }
    final safePlainBody = rfc822Body.displayPlainBody;
    final projectionData = message.emailBodyProjectionData(
      mixedBody: rfc822Body.isMixedBody,
      originalEnvelope: rfc822Body.isOriginalEnvelope,
    )..addAll(rfc822Body.textSourceData(safePlainBody));
    final normalizedHtml = HtmlContentCodec.normalizeHtml(rfc822Body.htmlBody);
    final cachedDerivation = normalizedHtml == null
        ? null
        : HtmlContentCodec.cachedEmailDerivations(normalizedHtml);
    if (safePlainBody != null) {
      final hasRenderableHtml =
          cachedDerivation != null &&
          _emailHtmlDerivationHasRenderableContent(cachedDerivation);
      return (
        message: message.copyWith(
          body: safePlainBody,
          htmlBody: hasRenderableHtml || cachedDerivation == null
              ? normalizedHtml
              : null,
          rfc822BodyStatus: EmailRfc822BodyStatus.hydrated,
          pseudoMessageData: projectionData,
        ),
        timedOut: false,
        linkMediaAction:
            _EmailLinkMediaMetadataHydrationAction.syncFromMessageBody,
      );
    }
    if (normalizedHtml == null &&
        HtmlContentCodec.normalizeHtml(message.htmlBody) != null) {
      return (
        message: message.copyWith(
          body: null,
          htmlBody: null,
          rfc822BodyStatus: EmailRfc822BodyStatus.unavailable,
          pseudoMessageData: projectionData,
        ),
        timedOut: false,
        linkMediaAction:
            _EmailLinkMediaMetadataHydrationAction.syncFromMessageBody,
      );
    }
    if (normalizedHtml == null) {
      return (
        message: message.copyWith(
          body: null,
          htmlBody: null,
          rfc822BodyStatus: EmailRfc822BodyStatus.unavailable,
          pseudoMessageData: projectionData,
        ),
        timedOut: false,
        linkMediaAction:
            _EmailLinkMediaMetadataHydrationAction.syncFromMessageBody,
      );
    }
    if (cachedDerivation == null) {
      return (
        message: message.copyWith(
          body: null,
          htmlBody: normalizedHtml,
          rfc822BodyStatus: EmailRfc822BodyStatus.hydrated,
          pseudoMessageData: projectionData,
        ),
        timedOut: false,
        linkMediaAction:
            _EmailLinkMediaMetadataHydrationAction.deferUntilHtmlDerivation,
      );
    }
    final visibleHtmlText = cachedDerivation.visibleBodyText.trim();
    final resolvedBody = visibleHtmlText;
    final hasRenderableHtml = _emailHtmlDerivationHasRenderableContent(
      cachedDerivation,
    );
    if (resolvedBody.isEmpty && !hasRenderableHtml) {
      return (
        message: message.copyWith(
          body: null,
          htmlBody: null,
          rfc822BodyStatus: EmailRfc822BodyStatus.unavailable,
          pseudoMessageData: projectionData,
        ),
        timedOut: false,
        linkMediaAction:
            _EmailLinkMediaMetadataHydrationAction.syncFromMessageBody,
      );
    }
    return (
      message: message.copyWith(
        body: resolvedBody.isEmpty ? null : resolvedBody,
        htmlBody: hasRenderableHtml ? normalizedHtml : null,
        rfc822BodyStatus: EmailRfc822BodyStatus.hydrated,
        pseudoMessageData: projectionData,
      ),
      timedOut: false,
      linkMediaAction:
          _EmailLinkMediaMetadataHydrationAction.syncFromMessageBody,
    );
  }

  Future<Message> _reconcileEmailBodyLinkMedia(
    XmppDatabase db,
    Message message,
    _EmailLinkMediaMetadataHydrationAction action, {
    required int accountId,
    required int deltaId,
  }) async {
    if (action != _EmailLinkMediaMetadataHydrationAction.syncFromMessageBody) {
      return message;
    }
    return syncEmailLinkMediaMetadataFromText(
      db: db,
      message: message,
      deltaAccountId: accountId,
      deltaMsgId: deltaId,
      text: message.body,
    );
  }

  bool _emailHtmlDerivationHasRenderableContent(
    EmailHtmlDerivation derivation,
  ) {
    return derivation.visibleBodyText.trim().isNotEmpty ||
        derivation.containsRemoteImages;
  }

  Future<void> mirrorDraftForFallback({
    required List<DraftRecipientData> recipients,
    required String text,
    String? subject,
    List<EmailAttachment> attachments = _emptyEmailAttachments,
  }) async {
    if (!isSmtpOnly) {
      return;
    }
    final chat = await _draftMirrorChatForRecipients(recipients);
    if (chat == null) {
      return;
    }
    await saveDraftToCore(
      chatId: chat.chatId,
      text: text,
      subject: subject,
      attachments: attachments,
    );
  }

  Future<bool> saveDraftToCore({
    required String chatId,
    required String text,
    String? subject,
    String? htmlBody,
    List<EmailAttachment> attachments = _emptyEmailAttachments,
  }) async {
    final binding = await _bindEmailChat(chatId);
    final deltaChatId = binding.deltaChatId;
    await _ensureReady();
    final normalizedSubject = _normalizeSubject(subject);
    final normalizedHtml = _normalizeDraftHtml(text: text, htmlBody: htmlBody);
    final attachment = _draftAttachmentForCore(attachments);
    final viewType = attachment == null
        ? DeltaMessageType.text
        : _viewTypeForDraftAttachment(attachment);
    final message = DeltaMessage(
      id: _coreDraftMessageId,
      chatId: deltaChatId,
      text: text,
      html: normalizedHtml,
      subject: normalizedSubject,
      viewType: viewType,
      filePath: attachment?.path,
      fileName: attachment?.fileName,
      fileMime: attachment?.mimeType,
      fileSize: attachment?.sizeBytes,
      width: attachment?.width,
      height: attachment?.height,
    );
    return _transport.setDraft(
      chatId: deltaChatId,
      message: message,
      accountId: binding.deltaAccountId,
    );
  }

  Future<void> clearMirroredDraftForFallback(
    List<DraftRecipientData> recipients,
  ) async {
    if (!isSmtpOnly) {
      return;
    }
    final chat = await _draftMirrorChatForRecipients(recipients);
    if (chat == null) {
      return;
    }
    await clearDraftFromCore(chat.chatId);
  }

  Future<bool> clearDraftFromCore(String chatId) async {
    await _ensureReady();
    final chat = await _storedEmailChat(chatId: chatId);
    final account = await _accountBindingForChat(chat);
    final deltaChatId = await _deltaChatIdForAccount(
      chat: chat,
      deltaAccountId: account.deltaAccountId,
    );
    if (deltaChatId == null) {
      return false;
    }
    return _transport.setDraft(
      chatId: deltaChatId,
      message: null,
      accountId: account.deltaAccountId,
    );
  }

  Future<DeltaMessage?> getDraftFromCore(String chatId) async {
    await _ensureReady();
    final chat = await _storedEmailChat(chatId: chatId);
    final account = await _accountBindingForChat(chat);
    final deltaChatId = await _deltaChatIdForAccount(
      chat: chat,
      deltaAccountId: account.deltaAccountId,
    );
    if (deltaChatId == null) {
      return null;
    }
    return _transport.getDraft(deltaChatId, accountId: account.deltaAccountId);
  }

  Future<Chat?> _draftMirrorChatForRecipients(
    List<DraftRecipientData> recipients,
  ) async {
    const int coreDraftRecipientLimit = 1;
    if (recipients.length != coreDraftRecipientLimit) {
      return null;
    }
    final recipient = recipients.single;
    final accountJid = recipient.accountJid;
    if (accountJid == null) {
      return null;
    }
    final db = await _databaseBuilder();
    final existing = await db.getDirectChat(
      accountJid: accountJid,
      peerJid: recipient.jid,
    );
    if (existing == null || !existing.defaultTransport.isEmail) {
      return null;
    }
    return ensureChatForEmailChat(existing.chatId);
  }

  Future<List<int>> getContactIds({int flags = 0, String? query}) async {
    await _ensureReady();
    final accountId = await _principalDeltaAccountId();
    return _transport.getContactIds(
      flags: flags,
      query: query,
      accountId: accountId,
    );
  }

  Future<List<int>> getBlockedContactIds() async {
    await _ensureReady();
    final accountId = await _principalDeltaAccountId();
    return _transport.getBlockedContactIds(accountId: accountId);
  }

  Future<bool> deleteContact(int contactId) async {
    await _ensureReady();
    final accountId = await _principalDeltaAccountId();
    return _transport.deleteContact(contactId, accountId: accountId);
  }

  Future<void> deleteContactsByNativeIds(Iterable<String> nativeIds) async {
    await _ensureReady();
    final accountId = await _principalDeltaAccountId();
    for (final nativeId in nativeIds) {
      final contactId = _parseDeltaContactId(nativeId);
      if (contactId == null) {
        continue;
      }
      await _guardDeltaOperation(
        operation: 'delete email contact',
        body: () => _transport.deleteContact(contactId, accountId: accountId),
      );
    }
    await syncContactsFromCore();
  }

  Future<DeltaContact?> getContact(int contactId) async {
    await _ensureReady();
    final accountId = await _principalDeltaAccountId();
    return _transport.getContact(contactId, accountId: accountId);
  }

  Future<List<DeltaContact>> _hydrateContactsByIds(
    List<int> ids, {
    required int accountId,
  }) async {
    if (ids.isEmpty) {
      return const <DeltaContact>[];
    }
    final contacts = <DeltaContact>[];
    for (
      var index = 0;
      index < ids.length;
      index += _contactHydrationConcurrentOps
    ) {
      final chunk = ids
          .skip(index)
          .take(_contactHydrationConcurrentOps)
          .toList();
      final hydratedContacts = await Future.wait(
        chunk.map(
          (contactId) => _transport.getContact(contactId, accountId: accountId),
        ),
      );
      for (final contact in hydratedContacts) {
        if (contact != null) {
          contacts.add(contact);
        }
      }
    }
    return contacts;
  }

  Future<List<DeltaContact>> getContacts({int flags = 0, String? query}) async {
    await _ensureReady();
    final accountId = await _principalDeltaAccountId();
    final ids = await _transport.getContactIds(
      flags: flags,
      query: query,
      accountId: accountId,
    );
    return _hydrateContactsByIds(ids, accountId: accountId);
  }

  Future<List<DeltaContact>> getBlockedContacts() async {
    await _ensureReady();
    final accountId = await _principalDeltaAccountId();
    final ids = await _transport.getBlockedContactIds(accountId: accountId);
    return _hydrateContactsByIds(ids, accountId: accountId);
  }
}

int? _parseDeltaContactId(String nativeId) {
  const prefix = 'delta_contact_';
  if (!nativeId.startsWith(prefix)) {
    return null;
  }
  return int.tryParse(nativeId.substring(prefix.length));
}

Map<String, bool> _normalizedEncryptionBetaMap(Map<String, bool> values) {
  final normalized = <String, bool>{};
  for (final entry in values.entries) {
    if (!entry.value) {
      continue;
    }
    final address = normalizedAddressValue(entry.key);
    if (address == null || address.isEmpty || !address.isValidEmailAddress) {
      continue;
    }
    normalized[address] = true;
  }
  return Map<String, bool>.unmodifiable(normalized);
}

final class _EmailCredentialRuntimeSession {
  int generation = 0;
  final Map<String, _EmailCredentialScopeState> _scopes =
      <String, _EmailCredentialScopeState>{};

  String? databasePrefix;
  String? databasePassphrase;
  EmailAccount? sessionCredentials;
  String? activeCredentialScope;

  bool get hasRuntimeCredentials =>
      databasePrefix != null && databasePassphrase != null;

  bool get hasActiveSession =>
      hasRuntimeCredentials &&
      activeCredentialScope != null &&
      activeAccount != null;

  bool get hasInMemoryReconnectContext => hasActiveSession;

  _EmailCredentialScopeState scopeState(String scope) {
    return _scopes.putIfAbsent(
      scope,
      () => _EmailCredentialScopeState(scope: scope),
    );
  }

  _EmailCredentialScopeState? existingScopeState(String? scope) {
    if (scope == null) {
      return null;
    }
    return _scopes[scope];
  }

  _EmailCredentialScopeState? get activeScopeState =>
      existingScopeState(activeCredentialScope);

  EmailAccount? get activeAccount => activeScopeState?.activeAccount;

  set activeAccount(EmailAccount? value) {
    final scope = activeScopeState;
    if (scope == null) {
      return;
    }
    scope.activeAccount = value;
  }

  void cacheSessionCredentials({
    required String address,
    required String? password,
  }) {
    final normalizedAddress = address.trim();
    if (normalizedAddress.isEmpty || password == null || password.isEmpty) {
      sessionCredentials = null;
      return;
    }
    sessionCredentials = EmailAccount(
      address: normalizedAddress,
      password: password,
    );
  }

  void clearSessionCredentials() {
    sessionCredentials = null;
  }

  void activateAccount({required String scope, required EmailAccount account}) {
    activeCredentialScope = scope;
    scopeState(scope).activeAccount = account;
  }

  void clearRuntime({bool clearEphemeralState = false}) {
    databasePrefix = null;
    databasePassphrase = null;
    final activeScope = activeScopeState;
    if (activeScope != null) {
      activeScope.activeAccount = null;
      activeScope.bootstrapFuture = null;
      activeScope.bootstrapOperationId = 0;
    }
    if (clearEphemeralState) {
      for (final scopeState in _scopes.values) {
        scopeState.isEphemerallyProvisioned = false;
        scopeState.hasEphemeralConnectionOverride = false;
      }
    }
    clearSessionCredentials();
    activeCredentialScope = null;
  }

  void invalidateBootstrapOperations() {
    for (final scopeState in _scopes.values) {
      scopeState.bootstrapOperationId += 1;
      scopeState.bootstrapFuture = null;
    }
  }

  void clearScope(
    String scope, {
    required bool preserveActiveSession,
    required bool clearEphemeralState,
  }) {
    final scopeState = _scopes[scope];
    if (scopeState == null) {
      return;
    }
    if (!preserveActiveSession && activeCredentialScope == scope) {
      activeCredentialScope = null;
      scopeState.activeAccount = null;
    }
    if (clearEphemeralState) {
      scopeState.isEphemerallyProvisioned = false;
      scopeState.hasEphemeralConnectionOverride = false;
    }
    if (!preserveActiveSession && !clearEphemeralState) {
      return;
    }
    if (scopeState.isEmpty) {
      _scopes.remove(scope);
    }
  }

  bool hasEphemeralConnectionOverride(String scope) =>
      scopeState(scope).hasEphemeralConnectionOverride;

  void markEphemeralConnectionOverride(String scope) {
    scopeState(scope).hasEphemeralConnectionOverride = true;
  }

  bool isEphemerallyProvisioned(String scope) =>
      scopeState(scope).isEphemerallyProvisioned;

  void markEphemerallyProvisioned(String scope) {
    scopeState(scope).isEphemerallyProvisioned = true;
  }

  void clearEphemeralProvisioning(String scope) {
    scopeState(scope).isEphemerallyProvisioned = false;
  }
}

final class _EmailCredentialScopeState {
  _EmailCredentialScopeState({required this.scope})
    : addressKey = CredentialStore.registerKey('email_address_$scope'),
      passwordKey = CredentialStore.registerKey('email_password_$scope'),
      provisionedKey = CredentialStore.registerKey('email_provisioned_$scope'),
      connectionOverrideKey = CredentialStore.registerKey(
        '${EmailService._connectionOverrideKeyPrefix}_$scope',
      );

  final String scope;
  final RegisteredCredentialKey addressKey;
  final RegisteredCredentialKey passwordKey;
  final RegisteredCredentialKey provisionedKey;
  final RegisteredCredentialKey connectionOverrideKey;
  final Map<String, RegisteredCredentialKey> _bootstrapKeys =
      <String, RegisteredCredentialKey>{};

  bool isEphemerallyProvisioned = false;
  bool hasEphemeralConnectionOverride = false;
  EmailAccount? activeAccount;
  Future<void>? bootstrapFuture;
  int bootstrapOperationId = 0;

  RegisteredCredentialKey bootstrapKeyFor(String databasePrefix) {
    final identifier =
        '${EmailService._emailBootstrapKeyPrefix}'
        '_${databasePrefix}_$scope';
    return _bootstrapKeys.putIfAbsent(
      databasePrefix,
      () => CredentialStore.registerKey(identifier),
    );
  }

  bool get isEmpty =>
      !isEphemerallyProvisioned &&
      !hasEphemeralConnectionOverride &&
      activeAccount == null &&
      bootstrapFuture == null &&
      bootstrapOperationId == 0;
}

final class _EmailNotificationQueueSession {
  final List<_PendingNotification> _pendingNotifications =
      <_PendingNotification>[];
  Timer? _notificationFlushTimer;

  void enqueue({
    required int chatId,
    required int msgId,
    required int accountId,
    required Duration flushDelay,
    required void Function() onFlush,
  }) {
    _pendingNotifications.add(
      _PendingNotification(chatId: chatId, msgId: msgId, accountId: accountId),
    );
    _notificationFlushTimer ??= Timer(flushDelay, () {
      _notificationFlushTimer = null;
      onFlush();
    });
  }

  Set<int> messageIdsForChat(int chatId, {required int accountId}) => {
    for (final entry in _pendingNotifications)
      if (entry.chatId == chatId && entry.accountId == accountId) entry.msgId,
  };

  void dropMessage({
    required int chatId,
    required int msgId,
    required int accountId,
  }) {
    _pendingNotifications.removeWhere(
      (entry) =>
          entry.chatId == chatId &&
          entry.msgId == msgId &&
          entry.accountId == accountId,
    );
    if (_pendingNotifications.isNotEmpty) return;
    _notificationFlushTimer?.cancel();
    _notificationFlushTimer = null;
  }

  void dropForAccount(int accountId) {
    _pendingNotifications.removeWhere((entry) => entry.accountId == accountId);
    if (_pendingNotifications.isNotEmpty) {
      return;
    }
    _notificationFlushTimer?.cancel();
    _notificationFlushTimer = null;
  }

  List<_PendingNotification> drain() {
    _notificationFlushTimer?.cancel();
    _notificationFlushTimer = null;
    if (_pendingNotifications.isEmpty) {
      return const <_PendingNotification>[];
    }
    final pending = List<_PendingNotification>.from(_pendingNotifications);
    _pendingNotifications.clear();
    return pending;
  }

  void clear() {
    _notificationFlushTimer?.cancel();
    _notificationFlushTimer = null;
    _pendingNotifications.clear();
  }
}

class _PendingNotification {
  const _PendingNotification({
    required this.chatId,
    required this.msgId,
    required this.accountId,
  });

  final int chatId;
  final int msgId;
  final int accountId;
}

final class _EmailNotificationTarget {
  const _EmailNotificationTarget({
    required this.message,
    required this.chat,
    required this.threadKey,
    required this.conversationTitle,
    required this.senderName,
  });

  final Message message;
  final Chat? chat;
  final String threadKey;
  final String conversationTitle;
  final String senderName;

  NotificationPreviewSetting? get previewSetting =>
      chat?.notificationPreviewSetting;

  String localizedTitle(AppLocalizations l10n) =>
      chat?.localizedDisplayName(l10n) ?? message.senderJid;

  String get senderKey => message.senderJid;

  DateTime? get sentAt => message.timestamp;

  bool get isGroupConversation => chat?.type == ChatType.groupChat;

  bool get ignoreChannelMute =>
      chat?.effectiveNotificationBehavior?.isAlwaysNotify ?? false;
}

final class _EmailNotificationDelivery {
  const _EmailNotificationDelivery({
    required this.target,
    required this.body,
    required this.threadKey,
    required this.showPreview,
  });

  final _EmailNotificationTarget target;
  final String body;
  final String threadKey;
  final bool showPreview;
}
