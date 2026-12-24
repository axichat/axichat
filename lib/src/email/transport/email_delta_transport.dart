// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/common/generate_random.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/calendar/models/calendar_collection.dart';
import 'package:axichat/src/email/models/email_attachment.dart';
import 'package:axichat/src/email/models/email_submission_result.dart';
import 'package:axichat/src/email/service/email_service_exception.dart'
    show EmailServiceExternalSendingUnavailableException;
import 'package:axichat/src/email/util/delta_jids.dart';
import 'package:axichat/src/email/util/email_header_safety.dart';
import 'package:axichat/src/hosted_account/hosted_account_service.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:delta_ffi/delta_safe.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/isolate.dart' show DriftRemoteException;
import 'package:logging/logging.dart';
import 'package:sqlite3/common.dart' show SqliteException;
import 'package:path/path.dart' as p;

import 'package:axichat/src/email/sync/delta_event_consumer.dart';

import 'package:axichat/src/email/transport/chat_transport.dart';

part 'email_delta_transport_migration.dart';

const _deltaConfigClearedValue = '';
const _deltaConfigKeyAddress = 'addr';
const _deltaConfigKeySendPassword = 'send_pw';
const _deltaConfigKeyMailServer = 'mail_server';
const _deltaConfigKeyMailPort = 'mail_port';
const _deltaConfigKeyMailSecurity = 'mail_security';
const _deltaConfigKeyMailUser = 'mail_user';
const _deltaConfigKeySendServer = 'send_server';
const _deltaConfigKeySendPort = 'send_port';
const _deltaConfigKeySendSecurity = 'send_security';
const _deltaConfigKeySendUser = 'send_user';
const String _deltaSecurityModeAutomatic = 'automatic';
const String _deltaSecurityModeAuto = 'auto';
const String _deltaSecurityModeSsl = 'ssl';
const String _deltaSecurityModeStartTls = 'starttls';
const String _deltaSecurityModePlain = 'plain';
const String _deltaSecurityModeAutoNumeric = '0';
const String _deltaSecurityModeSslNumeric = '1';
const String _deltaSecurityModeStartTlsNumeric = '2';
const String _deltaSecurityModePlainNumeric = '3';
const String _emailSecurityModePlainError =
    'Cleartext email security modes are not allowed.';
const String _accountHydrationFailedLog =
    'Failed to hydrate email account address.';
const int _deltaMessageIdUnset = DeltaMessageId.none;
const bool _defaultScheduleAccountHydration = true;

enum _DeltaSecurityModeResolution { auto, ssl, startTls, plain, unknown }

enum _DeltaEventDeliveryBlockReason { stopped, logout }

const _deltaOverrideConfigKeys = <String>[
  _deltaConfigKeySendPassword,
  _deltaConfigKeyMailServer,
  _deltaConfigKeyMailPort,
  _deltaConfigKeyMailSecurity,
  _deltaConfigKeyMailUser,
  _deltaConfigKeySendServer,
  _deltaConfigKeySendPort,
  _deltaConfigKeySendSecurity,
  _deltaConfigKeySendUser,
];

class _DeltaAccountSession {
  const _DeltaAccountSession({
    required this.accountId,
    required this.context,
    required this.consumer,
  });

  final int accountId;
  final DeltaContextHandle context;
  final DeltaEventConsumer? consumer;
}

DeltaCoreEvent _deltaEventForAccount({
  required DeltaCoreEvent event,
  required int accountId,
  bool preserveNativeAccountId = false,
}) {
  final eventAccountId = event.accountId;
  if (eventAccountId == accountId) {
    return event;
  }
  if (preserveNativeAccountId &&
      eventAccountId != null &&
      eventAccountId != DeltaAccountDefaults.legacyId) {
    return event;
  }
  return DeltaCoreEvent(
    type: event.type,
    data1: event.data1,
    data2: event.data2,
    data1Text: event.data1Text,
    data2Text: event.data2Text,
    accountId: accountId,
  );
}

class _DeltaBackgroundFetchEventSubscriptions {
  const _DeltaBackgroundFetchEventSubscriptions({
    required this.hadAccountsSubscription,
    required this.existingAccountSubscriptions,
  }) : blockedByLogout = false;

  const _DeltaBackgroundFetchEventSubscriptions.blockedByLogout()
    : hadAccountsSubscription = false,
      existingAccountSubscriptions = const <int>{},
      blockedByLogout = true;

  final bool hadAccountsSubscription;
  final Set<int> existingAccountSubscriptions;
  final bool blockedByLogout;
}

class EmailDeltaImexResult {
  const EmailDeltaImexResult({
    required this.accountId,
    required this.exportedPaths,
  });

  final int accountId;
  final List<String> exportedPaths;
}

final class EmailDeltaImexException implements Exception {
  const EmailDeltaImexException(this.message);

  final String message;

  @override
  String toString() => 'EmailDeltaImexException: $message';
}

final class EmailDeltaImexTimeoutException extends EmailDeltaImexException {
  const EmailDeltaImexTimeoutException()
    : super('Delta import/export timed out.');
}

final class EmailDeltaImexCancelledException extends EmailDeltaImexException {
  const EmailDeltaImexCancelledException()
    : super('Delta import/export was cancelled.');
}

abstract interface class EmailDeltaRuntime implements ChatTransport {
  static const String senderDisplayNameConfigKey = 'displayname';
  static const String bccSelfConfigKey = 'bcc_self';

  static String bccSelfValue(String address, {required bool isPrincipal}) =>
      isPrincipal && HostedAccountService.isHostedAccount(address) ? '1' : '0';

  static const Map<String, String> requiredCoreConfig = {
    'fetch_spam': '1',
    'send_chat_metadata': '0',
    'mvbox_move': '0',
    'only_fetch_mvbox': '0',
    'sync_msgs': '0',
    'stats_sending': '0',
  };

  static Future<void> applyRequiredCoreConfig(
    DeltaContextHandle context,
  ) async {
    for (final entry in requiredCoreConfig.entries) {
      if (await context.getConfig(entry.key) != entry.value) {
        await context.setConfig(key: entry.key, value: entry.value);
      }
    }
  }

  @override
  Stream<DeltaCoreEvent> get events;
  String? get selfJid;
  bool get accountsSupported;
  bool get accountsActive;
  int? get primaryAccountId;
  bool get isIoRunning;
  bool get persistsAppStateInternally;

  abstract void Function()? onRuntimeRestarted;

  void updateDatabaseOperationTracker(
    Future<T> Function<T>(Future<T> Function() operation)? tracker,
  );
  void updateStorageRelocationHandler(
    Future<void> Function(String databasePrefix, Map<String, String> paths)
    handler,
  );
  void updateEmailEncryptionBetaSettings(Map<String, bool> enabledByAddress);
  void hydrateAccountAddress({required String address, int? accountId});
  void setPrimaryAccountId(int? accountId);
  String? selfJidForAccount(int accountId);
  void addEventListener(void Function(DeltaCoreEvent event) listener);
  void removeEventListener(void Function(DeltaCoreEvent event) listener);

  Future<int?> authenticationSession({int? accountId});
  Future<bool> isConfigured({int? accountId});
  @override
  Future<void> configureAccount({
    required String address,
    required String password,
    Map<String, String> additional = const {},
    int? accountId,
    bool waitForNativeCompletion = false,
  });

  Future<void> waitForConfigurationCompletion();

  Future<void> cancelConfiguration();
  Future<void> stopEventDeliveryForLogout();
  Future<bool> bootstrapFromCore({int? accountId});
  Future<void> refreshChatlistSnapshot({int? accountId});
  Future<void> notifyNetworkAvailable();
  Future<void> notifyNetworkLost();
  Future<bool> performBackgroundFetch(Duration timeout, {int? linkedAccountId});

  Future<bool> performAccountFetch(Duration timeout, {required int accountId});
  Future<bool> performExistingHistoryImportFetch(
    Duration timeout, {
    int? accountId,
  });
  Future<String?> connectivityDetails({int? accountId});
  Future<DeltaChatSendCapabilities> chatSendCapabilities({
    required int chatId,
    int? accountId,
  });
  Future<DeltaContactPublicKeyRemoval> removeContactPublicKey({
    required String address,
    required String fingerprint,
    required int contactId,
    required int chatId,
    int? accountId,
  });
  Future<List<int>> accountIds();
  Future<int> createAccount({bool closed = true});
  Future<void> ensureAccountSession(int? accountId);
  Future<bool> removeAccount(int accountId);
  Future<String?> getCoreConfig(String key, {int? accountId});
  Future<String?> getSenderDisplayName({required int accountId});
  Future<String?> getOauth2Url({
    required String address,
    required String redirectUri,
    int? accountId,
  });
  Future<void> setCoreConfig({
    required String key,
    required String value,
    int? accountId,
  });
  Future<bool> setCoreConfigIfSupported({
    required String key,
    required String value,
    int? accountId,
  });
  Future<String> exportPrivateKey({
    required String address,
    required String passphrase,
    required bool create,
    required int accountId,
  });

  Future<bool> importPrivateKey({
    required String address,
    required String passphrase,
    required String armored,
    required String fingerprint,
    required int accountId,
  });

  Future<DeltaOpenPgpKeyMetadata> inspectOpenPgpKey({
    required String armored,
    required String expectedAddress,
    required DeltaOpenPgpKeyKind expectedKind,
    int? accountId,
  });
  Future<DeltaContactPublicKeyImport> importContactPublicKey({
    required String address,
    required String displayName,
    required String armoredPublicKey,
    int? accountId,
  });
  Future<EmailDeltaImexResult> runImex({
    required int mode,
    required String path,
    int? accountId,
    Duration timeout = const Duration(minutes: 2),
  });
  Future<void> cancelImex({int? accountId});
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
  });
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
  });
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
  });
  Future<bool> blockContact(String address, {int? accountId});
  Future<bool> unblockContact(String address, {int? accountId});
  Future<bool> markNoticedChat(int chatId, {int? accountId});
  Future<bool> markSeenMessages(List<int> messageIds, {int? accountId});
  Future<DeltaFreshMessageCount> getFreshMessageCountSafe(
    int chatId, {
    int? accountId,
  });
  Future<List<DeltaChatlistEntry>> getChatlist({int flags = 0, int? accountId});
  Future<DeltaChat?> getChat(int chatId, {int? accountId});
  Future<Map<int, List<int>>> getUnreadMessageIdsByChat({
    required int accountId,
    int? chatId,
    String? senderAddress,
  });
  Future<List<int>> getFreshMessageIds({int? accountId});
  Future<String> fetchMailboxHistory({
    required int accountId,
    required Map<String, Object?> request,
  });
  Future<String> fetchInboxHistoryPage({
    required int accountId,
    required int limit,
  });
  Future<int> maxMessageId({int? accountId});
  Future<List<int>> messageIdsAfter({
    required int afterId,
    required int limit,
    int? accountId,
  });
  Future<bool> canDeleteMessages(
    List<int> messageIds, {
    required int accountId,
  });
  Future<bool> deleteMessages(List<int> messageIds, {int? accountId});
  Future<List<int>> getChatMessageIds({
    required int chatId,
    int? beforeMessageId,
    int? accountId,
  });
  Future<void> hydrateMessages(List<int> messageIds, {int? accountId});
  Future<bool> setChatVisibility({
    required int chatId,
    required int visibility,
    int? accountId,
  });
  Future<bool> downloadFullMessage(int messageId, {int? accountId});
  Future<bool> resendMessages(
    List<int> messageIds, {
    int? accountId,
    Future<bool> Function(int accountId)? authorizeSubmission,
  });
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
  });
  Future<DeltaQuotedMessage?> getQuotedMessage(int messageId, {int? accountId});
  Future<int?> getReplyParentId(int messageId, {required int accountId});
  Future<bool> setDraft({
    required int chatId,
    DeltaMessage? message,
    int? accountId,
  });
  Future<DeltaMessage?> getDraft(int chatId, {int? accountId});
  Future<DeltaMessage?> getMessage(int messageId, {int? accountId});
  Future<DeltaMessageStatus?> getMessageStatus(int messageId, {int? accountId});

  Future<List<DeltaMessage>> getMessages(
    List<int> messageIds, {
    int? accountId,
  });
  Future<List<DeltaMessageStatus>> getMessageStatuses(
    List<int> messageIds, {
    int? accountId,
  });
  Future<String?> getMessageMimeHeaders(int messageId, {int? accountId});
  Future<DeltaOriginalRecipients?> getMessageOriginalRecipients(
    int messageId, {
    int? accountId,
  });

  Future<String?> getMessageReplyHeaders(
    int messageId, {
    required int accountId,
  });
  Future<String?> getMessageRfc724Mid(int messageId, {int? accountId});
  Future<List<int>> getMessageIdsByRfc724Mid(int messageId, {int? accountId});
  Future<Map<String, Object?>> getProviderSpamState(
    int messageId, {
    required int accountId,
  });
  Future<List<Map<String, Object?>>> getProviderSpamStates({
    required int afterMessageId,
    required int limit,
    required int accountId,
  });
  Future<void> queueProviderSpamMove(
    int messageId, {
    required int accountId,
    required bool spam,
  });

  Future<String?> getMessageInfo(int messageId, {int? accountId});
  Future<String?> getMessageDebugInfo(int messageId, {int? accountId});
  Future<String?> getMessageFullHtml(int messageId, {int? accountId});
  Future<DeltaMessageRfc822Body?> getMessageRfc822Body(
    int messageId, {
    int? accountId,
  });
  Future<List<int>> getContactIds({
    int flags = 0,
    String? query,
    int? accountId,
  });
  Future<List<int>> getBlockedContactIds({int? accountId});
  Future<bool> deleteContact(int contactId, {int? accountId});
  Future<DeltaContact?> getContact(int contactId, {int? accountId});
  Future<void> deleteStorageArtifacts({String? databasePrefix});
  @override
  Future<void> dispose({bool requestWorkerDispose = true});
}

class EmailDeltaTransport implements EmailDeltaRuntime {
  static const _defaultConfigurationTimeout = Duration(seconds: 60);
  static const _defaultConfigurationCancellationTimeout = Duration(seconds: 5);
  static const configurationResponseTimeout = Duration(seconds: 65);
  static const int _connectivityConnectedMin = 4000;

  EmailDeltaTransport({
    required Future<XmppDatabase> Function() databaseBuilder,
    Future<File> Function(String prefix)? deltaDatabaseFileBuilder,
    Future<T> Function<T>(Future<T> Function() operation)?
    databaseOperationTracker,
    DeltaSafe? deltaSafe,
    Logger? logger,
    String? Function()? xmppSelfJidProvider,
    DeltaProjectionDeferralPredicate? shouldDeferProjectionForEvent,
    DeltaProjectionDeferredCallback? onProjectionDeferred,
    bool persistEvents = true,
    bool useAccounts = false,
    Duration configurationTimeout = _defaultConfigurationTimeout,
    Duration configurationCancellationTimeout =
        _defaultConfigurationCancellationTimeout,
    this.onShutdownProgress,
  }) : _databaseBuilder = databaseBuilder,
       _deltaDatabaseFileBuilder = deltaDatabaseFileBuilder,
       _databaseOperationTracker = databaseOperationTracker,
       _deltaSafe = deltaSafe,
       _log = logger ?? Logger('EmailDeltaTransport'),
       _xmppSelfJidProvider = xmppSelfJidProvider,
       _shouldDeferProjectionForEvent = shouldDeferProjectionForEvent,
       _onProjectionDeferred = onProjectionDeferred,
       _persistEvents = persistEvents,
       _useAccounts = useAccounts,
       _configurationTimeout = configurationTimeout,
       _configurationCancellationTimeout = configurationCancellationTimeout;

  final Future<XmppDatabase> Function() _databaseBuilder;
  final Future<File> Function(String prefix)? _deltaDatabaseFileBuilder;
  Future<T> Function<T>(Future<T> Function() operation)?
  _databaseOperationTracker;
  Future<void> Function(String databasePrefix, Map<String, String> paths)?
  _storageRelocationHandler;
  DeltaSafe? _deltaSafe;
  final Logger _log;
  final void Function(String phase)? onShutdownProgress;
  final String? Function()? _xmppSelfJidProvider;
  final DeltaProjectionDeferralPredicate? _shouldDeferProjectionForEvent;
  final DeltaProjectionDeferredCallback? _onProjectionDeferred;
  final bool _persistEvents;
  final bool _useAccounts;
  final Duration _configurationTimeout;
  final Duration _configurationCancellationTimeout;

  DeltaAccountsHandle? _accounts;
  DeltaContextHandle? _context;
  bool _contextOpened = false;
  Future<void>? _contextOpening;
  final Map<int, Future<void>> _configurationCompletions = {};
  bool _ioRunning = false;
  final Map<int, _DeltaAccountSession> _accountSessions = {};
  Map<String, bool> _emailEncryptionBetaEnabledByAddress =
      const <String, bool>{};

  @override
  void Function()? onRuntimeRestarted;

  DeltaSafe get _delta =>
      _deltaSafe ??= DeltaSafe(onShutdownProgress: onShutdownProgress);

  @override
  void updateDatabaseOperationTracker(
    Future<T> Function<T>(Future<T> Function() operation)? tracker,
  ) {
    _databaseOperationTracker = tracker;
  }

  Future<T> _trackDatabaseOperation<T>(Future<T> Function() operation) {
    final tracker = _databaseOperationTracker;
    if (tracker == null) {
      return operation();
    }
    return tracker(operation);
  }

  @override
  void updateStorageRelocationHandler(
    Future<void> Function(String databasePrefix, Map<String, String> paths)
    handler,
  ) {
    _storageRelocationHandler = handler;
  }

  @override
  void updateEmailEncryptionBetaSettings(Map<String, bool> enabledByAddress) {
    final normalized = <String, bool>{};
    for (final entry in enabledByAddress.entries) {
      if (!entry.value) {
        continue;
      }
      final address = normalizedAddressValue(entry.key);
      if (address == null || address.isEmpty || !address.isValidEmailAddress) {
        continue;
      }
      normalized[address] = true;
    }
    _emailEncryptionBetaEnabledByAddress = Map<String, bool>.unmodifiable(
      normalized,
    );
  }

  final Map<int, StreamSubscription<DeltaCoreEvent>> _eventSubscriptions = {};
  final AsyncQueue _accountSessionQueue = AsyncQueue();
  final List<void Function(DeltaCoreEvent)> _eventListeners = [];
  final Set<int> _activeImexAccountIds = <int>{};
  StreamSubscription<DeltaCoreEvent>? _accountsEventSubscription;
  final Set<Future<void>> _activeEventOperations = <Future<void>>{};
  final Set<Future<void>> _activeCoreOperations = <Future<void>>{};
  int _coreOperationEpoch = 0;
  _DeltaEventDeliveryBlockReason? _eventDeliveryBlockReason;
  Future<void>? _logoutCancellation;
  Future<void>? _disposal;

  void _requireNotLoggingOut() {
    if (_logoutCancellation != null) {
      throw const DeltaOperationException(
        'Email transport is stopping for logout.',
      );
    }
  }

  bool get _eventDeliveryBlocked => _eventDeliveryBlockReason != null;

  bool get _eventDeliveryBlockedForLogout =>
      _eventDeliveryBlockReason == _DeltaEventDeliveryBlockReason.logout;

  String? _databasePrefix;
  String? _databasePassphrase;
  final Map<int, String> _accountAddresses = {};
  int? _primaryAccountId;

  Future<T> _trackCoreOperation<T>(Future<T> Function() operation) {
    final future = Future<T>.sync(operation);
    late final Future<void> tracked;
    tracked = future.then<void>((_) {}, onError: (_, _) {});
    _activeCoreOperations.add(tracked);
    tracked.whenComplete(() {
      _activeCoreOperations.remove(tracked);
    });
    return future;
  }

  Future<T> _trackEventOperation<T>(Future<T> Function() operation) {
    final future = Future<T>.sync(operation);
    late final Future<void> tracked;
    tracked = future.then<void>((_) {}, onError: (_, _) {});
    _activeEventOperations.add(tracked);
    tracked.whenComplete(() {
      _activeEventOperations.remove(tracked);
    });
    return future;
  }

  Future<void> _awaitActiveEventOperations() async {
    while (_activeEventOperations.isNotEmpty) {
      await Future.wait(_activeEventOperations.toList(growable: false));
    }
  }

  Future<void> _awaitActiveCoreOperations() async {
    while (_activeCoreOperations.isNotEmpty ||
        _configurationCompletions.isNotEmpty) {
      await Future.wait([
        ..._activeCoreOperations,
        ..._configurationCompletions.values,
      ]);
    }
  }

  void _invalidateCoreOperationEpoch() {
    _coreOperationEpoch += 1;
  }

  bool _isCurrentCoreOperationEpoch(int epoch) => epoch == _coreOperationEpoch;

  @override
  Stream<DeltaCoreEvent> get events =>
      _accounts?.events() ??
      _context?.events() ??
      const Stream<DeltaCoreEvent>.empty();

  @override
  String? get selfJid => _selfJidForAccount(_primaryAccountId);

  @override
  void hydrateAccountAddress({required String address, int? accountId}) {
    if (address.isEmpty) return;
    final resolvedAccountId = _resolveAccountIdForRequest(accountId);
    if (resolvedAccountId == null) return;
    _accountAddresses[resolvedAccountId] = address;
  }

  Future<void> _scheduleAccountAddressHydration({
    required DeltaContextHandle context,
    required int accountId,
  }) async {
    try {
      await _hydrateAccountAddressFromCore(
        context: context,
        accountId: accountId,
      );
    } on Exception catch (error, stackTrace) {
      _log.fine(_accountHydrationFailedLog, error, stackTrace);
    }
  }

  Future<void> _hydrateAccountAddressFromCore({
    required DeltaContextHandle context,
    required int accountId,
  }) async {
    final rawAddress = await context.getConfig(_deltaConfigKeyAddress);
    final normalizedAddress = rawAddress?.trim() ?? '';
    if (normalizedAddress.isEmpty || normalizedAddress.isDeltaPlaceholderJid) {
      return;
    }
    hydrateAccountAddress(address: normalizedAddress, accountId: accountId);
    if (!_persistEvents) {
      return;
    }
    final db = await _databaseBuilder();
    final xmppSelfJid = _xmppSelfJidProvider?.call();
    await db.replaceDeltaPlaceholderSelfJids(
      deltaAccountId: accountId,
      resolvedAddress: normalizedAddress,
      placeholderJids: deltaPlaceholderJids,
      selfJid: xmppSelfJid,
      emailSelfJid: normalizedAddress,
    );
  }

  @override
  Future<void> ensureInitialized({
    required String databasePrefix,
    required String databasePassphrase,
  }) async {
    final disposal = _disposal;
    await disposal;
    if (disposal != null) {
      _disposal = null;
      _logoutCancellation = null;
      _eventDeliveryBlockReason = null;
    }
    _requireNotLoggingOut();
    final prefixChanged =
        _databasePrefix != null && _databasePrefix != databasePrefix;
    final passphraseChanged =
        _databasePassphrase != null &&
        _databasePassphrase != databasePassphrase;
    if (prefixChanged || passphraseChanged) {
      await stop();
      await _teardownContext();
    }

    _requireNotLoggingOut();

    _databasePrefix = databasePrefix;
    _databasePassphrase = databasePassphrase;
  }

  @override
  Future<bool> isConfigured({int? accountId}) async {
    if (_databasePrefix == null || _databasePassphrase == null) {
      return false;
    }
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    return session?.context.isConfigured ?? false;
  }

  @override
  Future<void> configureAccount({
    required String address,
    required String password,
    Map<String, String> additional = const {},
    int? accountId,
    bool waitForNativeCompletion = false,
  }) async {
    _requireNotLoggingOut();
    _requireConfigurationComplete();
    if (_context == null) {
      if (_databasePrefix == null || _databasePassphrase == null) {
        throw StateError('Call ensureInitialized before configureAccount');
      }
    }
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    if (session == null) {
      throw StateError('Transport not initialized');
    }
    final resolvedAccountId = session.accountId;
    _accountAddresses[resolvedAccountId] = address;
    final context = session.context;
    if (_ioRunning) {
      throw const DeltaOperationException(
        'Stop email IO before configuring an account.',
      );
    }
    _requireConfigurationComplete();
    final elapsed = Stopwatch()..start();
    _log.fine('Email configuration: preparing settings.');
    final operation = () async {
      final secured = {
        ...additional,
        ...EmailDeltaRuntime.requiredCoreConfig,
        EmailDeltaRuntime.bccSelfConfigKey: EmailDeltaRuntime.bccSelfValue(
          address,
          isPrincipal: resolvedAccountId == _primaryAccountId,
        ),
      };
      for (final key in [
        _deltaConfigKeyMailSecurity,
        _deltaConfigKeySendSecurity,
      ]) {
        final value = secured[key];
        if (value == null || value.isEmpty) {
          secured[key] = _deltaSecurityModeSslNumeric;
          continue;
        }
        final mode = _resolveSecurityMode(_normalizeSecurityMode(value));
        secured[key] = switch (mode) {
          _DeltaSecurityModeResolution.ssl => _deltaSecurityModeSslNumeric,
          _DeltaSecurityModeResolution.startTls =>
            _deltaSecurityModeStartTlsNumeric,
          _DeltaSecurityModeResolution.auto => _deltaSecurityModeSslNumeric,
          _DeltaSecurityModeResolution.plain ||
          _DeltaSecurityModeResolution.unknown =>
            throw const DeltaTransportSecurityException(
              _emailSecurityModePlainError,
            ),
        };
      }
      final overrideKeys = secured.keys.toSet();
      for (final key in _deltaOverrideConfigKeys) {
        if (!overrideKeys.contains(key)) {
          await context.setConfig(key: key, value: _deltaConfigClearedValue);
        }
      }
      secured['imap_certificate_checks'] = '1';
      _requireNotLoggingOut();
      _log.fine('Email configuration: native call started.');
      await context.configureAccount(
        address: address,
        password: password,
        additional: secured,
      );
    }();
    final completion = operation.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {
        if (error is! DeltaSafeException) {
          Error.throwWithStackTrace(error, stack);
        }
      },
    );
    _configurationCompletions[resolvedAccountId] = completion;
    unawaited(
      completion.whenComplete(() {
        if (identical(
          _configurationCompletions[resolvedAccountId],
          completion,
        )) {
          _configurationCompletions.remove(resolvedAccountId);
        }
      }),
    );
    try {
      await operation.timeout(_configurationTimeout);
      _log.fine(
        'Email configuration succeeded in ${elapsed.elapsedMilliseconds} ms.',
      );
    } on DeltaSafeException catch (error) {
      _log.fine(
        'Email configuration failed (${error.runtimeType}) after ${elapsed.elapsedMilliseconds} ms.',
      );
      rethrow;
    } on TimeoutException {
      _log.fine(
        'Email configuration deadline reached after ${elapsed.elapsedMilliseconds} ms.',
      );
      await cancelConfiguration();
      if (waitForNativeCompletion) {
        await operation;
        return;
      }
      try {
        await operation.timeout(_configurationCancellationTimeout);
      } on TimeoutException {
        throw const DeltaConfigurationTimeoutException();
      } on DeltaSafeException {
        throw const DeltaConfigurationTimeoutException();
      }
    }
  }

  @override
  Future<void> cancelConfiguration() async {
    for (final id in _configurationCompletions.keys.toList(growable: false)) {
      final session = _accountSessions[id];
      if (session != null) await session.context.stopOngoingProcess();
    }
  }

  @override
  Future<void> waitForConfigurationCompletion() async {
    await Future.wait<void>(_configurationCompletions.values);
  }

  void _requireConfigurationComplete() {
    if (_configurationCompletions.isNotEmpty) {
      throw const DeltaOperationException(
        'Email account configuration is still finishing.',
      );
    }
  }

  @override
  Future<void> start() async {
    _requireNotLoggingOut();
    _requireConfigurationComplete();
    await _ensureContextReady();
    final sessions = await _resolveSessions();
    _requireNotLoggingOut();
    _requireConfigurationComplete();
    if (_accounts != null) {
      await _accounts!.startIo();
    } else {
      await _context!.startIo();
    }
    _ioRunning = true;
    _requireNotLoggingOut();
    _eventDeliveryBlockReason = null;
    for (final session in sessions) {
      _attachEventSubscription(session);
    }
  }

  String _normalizeSecurityMode(String? value) {
    final trimmed = value?.trim().toLowerCase();
    return trimmed ?? '';
  }

  _DeltaSecurityModeResolution _resolveSecurityMode(String value) {
    switch (value) {
      case _deltaSecurityModeAutomatic:
      case _deltaSecurityModeAuto:
      case _deltaSecurityModeAutoNumeric:
        return _DeltaSecurityModeResolution.auto;
      case _deltaSecurityModeSsl:
      case _deltaSecurityModeSslNumeric:
        return _DeltaSecurityModeResolution.ssl;
      case _deltaSecurityModeStartTls:
      case _deltaSecurityModeStartTlsNumeric:
        return _DeltaSecurityModeResolution.startTls;
      case _deltaSecurityModePlain:
      case _deltaSecurityModePlainNumeric:
        return _DeltaSecurityModeResolution.plain;
      default:
        return _DeltaSecurityModeResolution.unknown;
    }
  }

  @override
  Future<void> stop() async {
    onShutdownProgress?.call('native IO stop started');
    final wasIoRunning = _ioRunning;
    Object? stopError;
    StackTrace? stopStackTrace;
    try {
      await stopEventDeliveryAndAwaitActiveOperations();
    } on Exception catch (error, stackTrace) {
      stopError = error;
      stopStackTrace = stackTrace;
    }
    if (wasIoRunning) {
      try {
        if (_accounts != null) {
          await _accounts?.stopIo();
        } else {
          await _context?.stopIo();
        }
        _ioRunning = false;
      } on Exception catch (error, stackTrace) {
        stopError ??= error;
        stopStackTrace ??= stackTrace;
      }
    }
    if (stopError != null) {
      Error.throwWithStackTrace(stopError, stopStackTrace!);
    }
    onShutdownProgress?.call('native IO stop finished');
  }

  Future<void> stopEventDeliveryAndAwaitActiveOperations() async {
    Object? eventDeliveryError;
    StackTrace? eventDeliveryStackTrace;
    try {
      await _stopEventDelivery(_DeltaEventDeliveryBlockReason.stopped);
    } on Exception catch (error, stackTrace) {
      eventDeliveryError = error;
      eventDeliveryStackTrace = stackTrace;
    }
    await _awaitActiveCoreOperations();
    if (eventDeliveryError != null) {
      Error.throwWithStackTrace(eventDeliveryError, eventDeliveryStackTrace!);
    }
  }

  @override
  Future<void> stopEventDeliveryForLogout() async {
    await requestLogoutCancellation();
    onShutdownProgress?.call('event delivery drain started');
    await _stopEventDelivery(_DeltaEventDeliveryBlockReason.logout);
    onShutdownProgress?.call('event delivery drain finished');
  }

  Future<void> requestLogoutCancellation() {
    final pending = _logoutCancellation;
    if (pending != null) return pending;
    _eventDeliveryBlockReason = _DeltaEventDeliveryBlockReason.logout;
    _invalidateCoreOperationEpoch();
    return _logoutCancellation = _cancelLogoutOperations();
  }

  Future<void> _cancelLogoutOperations() async {
    onShutdownProgress?.call('native cancellation started');
    final contexts = <DeltaContextHandle>{
      ?_context,
      for (final session in _accountSessions.values) session.context,
    };
    await Future.wait<void>([
      if (_accounts != null) _accounts!.cancelBackgroundFetch(),
      for (final context in contexts) context.cancelBackgroundFetch(),
      cancelConfiguration(),
    ]);
    onShutdownProgress?.call('native cancellation finished');
  }

  Future<void> _stopEventDelivery(_DeltaEventDeliveryBlockReason reason) async {
    if (reason == _DeltaEventDeliveryBlockReason.logout ||
        _eventDeliveryBlockReason == null) {
      _eventDeliveryBlockReason = reason;
    }
    _invalidateCoreOperationEpoch();
    Object? cancellationError;
    StackTrace? cancellationStackTrace;
    try {
      await _cancelAccountsEventSubscription();
    } on Exception catch (error, stackTrace) {
      cancellationError ??= error;
      cancellationStackTrace ??= stackTrace;
    }
    for (final subscription in _eventSubscriptions.values.toList(
      growable: false,
    )) {
      try {
        await subscription.cancel();
      } on Exception catch (error, stackTrace) {
        cancellationError ??= error;
        cancellationStackTrace ??= stackTrace;
      }
    }
    _eventSubscriptions.clear();
    await _awaitActiveEventOperations();
    if (cancellationError != null) {
      Error.throwWithStackTrace(cancellationError, cancellationStackTrace!);
    }
  }

  @override
  Future<void> dispose({bool requestWorkerDispose = true}) =>
      _disposal ??= _dispose();

  Future<void> _dispose() async {
    await _logoutCancellation;
    await stop();
    onShutdownProgress?.call('native handle release started');
    await _teardownContext();
    onShutdownProgress?.call('native handle release finished');
    _eventListeners.clear();
  }

  @override
  Future<bool> bootstrapFromCore({int? accountId}) async {
    if (_databasePrefix == null || _databasePassphrase == null) {
      return false;
    }
    await _ensureContextReady();
    final sessions = await _resolveSessions(accountId: accountId);
    if (sessions.isEmpty) {
      return false;
    }
    var didBootstrap = false;
    for (final session in sessions) {
      if (await session.consumer?.bootstrapFromCore() == true) {
        didBootstrap = true;
      }
    }
    return didBootstrap;
  }

  @override
  Future<void> refreshChatlistSnapshot({int? accountId}) =>
      _trackCoreOperation(() => _refreshChatlistSnapshot(accountId: accountId));

  Future<void> _refreshChatlistSnapshot({int? accountId}) async {
    final epoch = _coreOperationEpoch;
    if (_databasePrefix == null || _databasePassphrase == null) {
      return;
    }
    await _ensureContextReady();
    if (!_isCurrentCoreOperationEpoch(epoch)) {
      return;
    }
    final sessions = await _resolveSessions(accountId: accountId);
    for (final session in sessions) {
      if (!_isCurrentCoreOperationEpoch(epoch)) {
        return;
      }
      await session.consumer?.refreshChatlistSnapshot(
        isCurrent: () => _isCurrentCoreOperationEpoch(epoch),
      );
    }
  }

  @override
  Future<void> notifyNetworkAvailable() async {
    if (_databasePrefix == null || _databasePassphrase == null) {
      return;
    }
    await _ensureContextReady();
    final accounts = _accounts;
    if (accounts != null) {
      await accounts.maybeNetworkAvailable();
      return;
    }
    await _context?.maybeNetworkAvailable();
  }

  @override
  Future<void> notifyNetworkLost() async {
    if (_databasePrefix == null || _databasePassphrase == null) {
      return;
    }
    await _ensureContextReady();
    final accounts = _accounts;
    if (accounts != null) {
      await accounts.maybeNetworkLost();
      return;
    }
    await _context?.maybeNetworkLost();
  }

  @override
  Future<bool> performBackgroundFetch(
    Duration timeout, {
    int? linkedAccountId,
  }) => _trackCoreOperation(
    () => _performBackgroundFetch(timeout, linkedAccountId, linkedOnly: true),
  );

  @override
  Future<bool> performAccountFetch(
    Duration timeout, {
    required int accountId,
  }) => _trackCoreOperation(
    () => _performBackgroundFetch(timeout, accountId, linkedOnly: false),
  );

  Future<bool> _performBackgroundFetch(
    Duration timeout,
    int? accountId, {
    required bool linkedOnly,
  }) async {
    final epoch = _coreOperationEpoch;
    _requireConfigurationComplete();
    if (_eventDeliveryBlockedForLogout) {
      return false;
    }
    await _ensureContextReady();
    if (!_isCurrentCoreOperationEpoch(epoch) ||
        _eventDeliveryBlockedForLogout) {
      return false;
    }
    final temporarySubscriptions =
        await _attachBackgroundFetchEventSubscriptions();
    if (temporarySubscriptions.blockedByLogout) {
      return false;
    }
    try {
      _requireConfigurationComplete();
      final available = await accountIds();
      final List<int> ids;
      if (accountId == null) {
        ids = available;
      } else {
        final primary = _primaryAccountId;
        if (primary == null ||
            !available.contains(primary) ||
            !available.contains(accountId) ||
            (linkedOnly && (!_useAccounts || accountId == primary))) {
          return false;
        }
        ids = [accountId];
      }
      if (ids.isEmpty || !_isCurrentCoreOperationEpoch(epoch)) {
        return false;
      }
      final results = await Future.wait(
        ids.map((id) async {
          final session = await _ensureSession(accountId: id);
          if (session == null ||
              !_isCurrentCoreOperationEpoch(epoch) ||
              !identical(_accountSessions[id], session)) {
            return false;
          }
          if (!session.context.isConfigured) {
            final primary = _primaryAccountId;
            if (accountId != null ||
                primary == null ||
                id == primary ||
                !available.contains(primary) ||
                _accountAddresses.containsKey(id)) {
              return false;
            }
            final address = await session.context.getConfig(
              _deltaConfigKeyAddress,
            );
            return (address == null || address.isEmpty) &&
                _isCurrentCoreOperationEpoch(epoch) &&
                identical(_accountSessions[id], session);
          }
          final fetched = await session.context.backgroundFetch(timeout);
          if (!fetched ||
              !_isCurrentCoreOperationEpoch(epoch) ||
              !identical(_accountSessions[id], session)) {
            return false;
          }
          return !_ioRunning ||
              session.context.connectivity() >= _connectivityConnectedMin;
        }),
      );
      return results.every((fetched) => fetched);
    } on DeltaOperationException {
      if (_eventDeliveryBlockedForLogout) return false;
      rethrow;
    } finally {
      await _detachBackgroundFetchEventSubscriptions(temporarySubscriptions);
    }
  }

  @override
  Future<bool> performExistingHistoryImportFetch(
    Duration timeout, {
    int? accountId,
  }) async {
    _requireConfigurationComplete();
    if (_eventDeliveryBlockedForLogout) {
      return false;
    }
    await _ensureContextReady();
    if (_eventDeliveryBlockedForLogout) {
      return false;
    }
    final temporarySubscriptions =
        await _attachBackgroundFetchEventSubscriptions();
    if (temporarySubscriptions.blockedByLogout) {
      return false;
    }
    try {
      final sessions = await _resolveSessions(accountId: accountId);
      if (sessions.isEmpty) {
        return false;
      }
      var fetched = false;
      for (final session in sessions) {
        fetched = await session.context.backgroundFetch(timeout) || fetched;
      }
      return fetched;
    } finally {
      await _detachBackgroundFetchEventSubscriptions(temporarySubscriptions);
    }
  }

  Future<_DeltaBackgroundFetchEventSubscriptions>
  _attachBackgroundFetchEventSubscriptions() async {
    if (_eventDeliveryBlockedForLogout) {
      return const _DeltaBackgroundFetchEventSubscriptions.blockedByLogout();
    }
    final hadAccountsSubscription = _accountsEventSubscription != null;
    final existingAccountSubscriptions = Set<int>.of(_eventSubscriptions.keys);
    if (_accounts != null) {
      _ensureAccountsEventSubscription(allowWhileBlocked: true);
    } else {
      final sessions = await _resolveSessions();
      if (_eventDeliveryBlockedForLogout) {
        return const _DeltaBackgroundFetchEventSubscriptions.blockedByLogout();
      }
      for (final session in sessions) {
        _attachEventSubscription(session, allowWhileBlocked: true);
      }
    }
    return _DeltaBackgroundFetchEventSubscriptions(
      hadAccountsSubscription: hadAccountsSubscription,
      existingAccountSubscriptions: existingAccountSubscriptions,
    );
  }

  Future<void> _detachBackgroundFetchEventSubscriptions(
    _DeltaBackgroundFetchEventSubscriptions subscriptions,
  ) async {
    if (_ioRunning) {
      return;
    }
    await _awaitActiveEventOperations();
    if (_ioRunning) {
      return;
    }
    if (!subscriptions.hadAccountsSubscription) {
      await _cancelAccountsEventSubscription();
    }
    for (final accountId in _eventSubscriptions.keys.toList(growable: false)) {
      if (subscriptions.existingAccountSubscriptions.contains(accountId)) {
        continue;
      }
      final subscription = _eventSubscriptions.remove(accountId);
      await subscription?.cancel();
    }
  }

  @override
  Future<int?> connectivity({int? accountId}) async {
    if (_databasePrefix == null || _databasePassphrase == null) {
      return null;
    }
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    return session?.context.connectivity();
  }

  @override
  Future<String?> connectivityDetails({int? accountId}) async {
    if (_databasePrefix == null || _databasePassphrase == null) {
      return null;
    }
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    return session?.context.connectivityDetails();
  }

  @override
  Future<DeltaChatSendCapabilities> chatSendCapabilities({
    required int chatId,
    int? accountId,
  }) async {
    if (_databasePrefix == null || _databasePassphrase == null) {
      return const DeltaChatSendCapabilities(exists: false);
    }
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return const DeltaChatSendCapabilities(exists: false);
    }
    return context.chatSendCapabilities(chatId);
  }

  @override
  Future<DeltaContactPublicKeyRemoval> removeContactPublicKey({
    required String address,
    required String fingerprint,
    required int contactId,
    required int chatId,
    int? accountId,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      throw const DeltaOperationException('Delta account is unavailable');
    }
    return context.removeContactPublicKey(
      address: address,
      fingerprint: fingerprint,
      contactId: contactId,
      chatId: chatId,
    );
  }

  @override
  bool get accountsSupported => _useAccounts;

  @override
  bool get accountsActive => _useAccounts && _accounts != null;

  @override
  int? get primaryAccountId => _primaryAccountId;

  @override
  bool get isIoRunning => _ioRunning;

  @override
  bool get persistsAppStateInternally => _persistEvents;

  @override
  void setPrimaryAccountId(int? accountId) {
    if (accountId == DeltaAccountDefaults.legacyId) {
      throw ArgumentError.value(
        accountId,
        'accountId',
        'Legacy Delta account IDs cannot identify the primary account.',
      );
    }
    _primaryAccountId = _resolveAccountIdForRequest(accountId);
  }

  @override
  String? selfJidForAccount(int accountId) {
    return _selfJidForAccount(accountId);
  }

  @override
  Future<List<int>> accountIds() async {
    await _ensureContextReady();
    final accounts = _accounts;
    if (_useAccounts && accounts != null) {
      final ids = await accounts.accountIds();
      return _singleSupportedAccountIds(ids);
    }
    return const <int>[DeltaAccountDefaults.singleContextId];
  }

  @override
  Future<int> createAccount({bool closed = true}) async {
    _requireConfigurationComplete();
    await _ensureContextReady();
    _requireConfigurationComplete();
    if (!_useAccounts) {
      throw const DeltaOperationException('Delta accounts unavailable');
    }
    final accounts = _accounts;
    if (accounts == null) {
      throw const DeltaOperationException('Delta accounts unavailable');
    }
    if (!closed) {
      throw const DeltaOperationException(
        'Delta accounts must be created closed before configuration',
      );
    }
    final accountId = await accounts.addClosedAccount();
    if (accountId == DeltaAccountDefaults.legacyId) {
      throw const DeltaAllocationException('Failed to allocate Delta account');
    }
    return accountId;
  }

  @override
  Future<void> ensureAccountSession(int? accountId) async {
    await _ensureContextReady();
    await _ensureSession(accountId: accountId);
  }

  @override
  Future<bool> removeAccount(int accountId) async {
    _requireConfigurationComplete();
    await _ensureContextReady();
    return _accountSessionQueue.run(() async {
      _requireConfigurationComplete();
      final accounts = _accounts;
      if (accounts == null) {
        return false;
      }
      await _removeSession(accountId);
      final removed = await accounts.removeAccount(accountId);
      if (removed) {
        _accountAddresses.remove(accountId);
        if (_primaryAccountId == accountId) {
          _primaryAccountId = null;
        }
      }
      return removed;
    });
  }

  @override
  Future<int?> authenticationSession({int? accountId}) async {
    if (accountId == null || _logoutCancellation != null || _disposal != null) {
      return null;
    }
    final session = _accountSessions[accountId];
    try {
      return session?.context.authenticationSession;
    } on DeltaStateException {
      return null;
    }
  }

  @override
  Future<String?> getCoreConfig(String key, {int? accountId}) async {
    if (_databasePrefix == null || _databasePassphrase == null) {
      return null;
    }
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return null;
    }
    return context.getConfig(key);
  }

  @override
  Future<String?> getSenderDisplayName({required int accountId}) =>
      getCoreConfig(
        EmailDeltaRuntime.senderDisplayNameConfigKey,
        accountId: accountId,
      );

  @override
  Future<String?> getOauth2Url({
    required String address,
    required String redirectUri,
    int? accountId,
  }) async {
    if (_databasePrefix == null || _databasePassphrase == null) {
      return null;
    }
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return null;
    }
    return context.getOauth2Url(address: address, redirectUri: redirectUri);
  }

  @override
  Future<void> setCoreConfig({
    required String key,
    required String value,
    int? accountId,
  }) async {
    _requireConfigurationComplete();
    if (_databasePrefix == null || _databasePassphrase == null) {
      return;
    }
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return;
    }
    await context.setConfig(key: key, value: value);
  }

  @override
  Future<bool> setCoreConfigIfSupported({
    required String key,
    required String value,
    int? accountId,
  }) async {
    _requireConfigurationComplete();
    if (_databasePrefix == null || _databasePassphrase == null) {
      return false;
    }
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return false;
    }
    return context.setConfigIfSupported(key: key, value: value);
  }

  @override
  Future<String> exportPrivateKey({
    required String address,
    required String passphrase,
    required bool create,
    required int accountId,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    if (session == null || session.accountId != accountId) {
      throw const DeltaOperationException('Key account unavailable');
    }
    return session.context.exportPrivateKey(
      address: address,
      passphrase: passphrase,
      create: create,
    );
  }

  @override
  Future<bool> importPrivateKey({
    required String address,
    required String passphrase,
    required String armored,
    required String fingerprint,
    required int accountId,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    if (session == null || session.accountId != accountId) {
      throw const DeltaOperationException('Key account unavailable');
    }
    return session.context.importPrivateKey(
      address: address,
      passphrase: passphrase,
      armored: armored,
      fingerprint: fingerprint,
    );
  }

  @override
  Future<DeltaOpenPgpKeyMetadata> inspectOpenPgpKey({
    required String armored,
    required String expectedAddress,
    required DeltaOpenPgpKeyKind expectedKind,
    int? accountId,
  }) async {
    if (_databasePrefix == null || _databasePassphrase == null) {
      throw StateError('Transport not initialized');
    }
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      throw StateError('Transport not initialized');
    }
    return context.inspectOpenPgpKey(
      armored: armored,
      expectedAddress: expectedAddress,
      expectedKind: expectedKind,
    );
  }

  @override
  Future<DeltaContactPublicKeyImport> importContactPublicKey({
    required String address,
    required String displayName,
    required String armoredPublicKey,
    int? accountId,
  }) async {
    if (_databasePrefix == null || _databasePassphrase == null) {
      throw StateError('Transport not initialized');
    }
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      throw StateError('Transport not initialized');
    }
    return context.importContactPublicKey(
      address: address,
      displayName: displayName,
      armoredPublicKey: armoredPublicKey,
    );
  }

  @override
  Future<EmailDeltaImexResult> runImex({
    required int mode,
    required String path,
    int? accountId,
    Duration timeout = const Duration(minutes: 2),
  }) async {
    if (mode != DeltaImexMode.importSelfKeys) {
      throw const EmailDeltaImexException(
        'Only private key import is supported by this operation.',
      );
    }
    if (_databasePrefix == null || _databasePassphrase == null) {
      throw StateError('Transport not initialized');
    }
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    if (session == null) {
      throw StateError('Transport not initialized');
    }
    final resolvedAccountId = session.accountId;
    if (!_activeImexAccountIds.add(resolvedAccountId)) {
      throw EmailDeltaImexException(
        'Delta import/export already running for account $resolvedAccountId.',
      );
    }
    final context = session.context;
    try {
      return await _runImexForContext(
        context: context,
        accountId: resolvedAccountId,
        mode: mode,
        path: path,
        timeout: timeout,
      );
    } finally {
      _activeImexAccountIds.remove(resolvedAccountId);
    }
  }

  @override
  Future<void> cancelImex({int? accountId}) async {
    if (_databasePrefix == null || _databasePassphrase == null) {
      return;
    }
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return;
    }
    await context.stopOngoingProcess();
  }

  List<int> _singleSupportedAccountIds(Iterable<int> accountIds) {
    final seen = <int>{};
    final ids = <int>[];
    for (final accountId in accountIds) {
      if (accountId == DeltaAccountDefaults.legacyId) {
        continue;
      }
      if (seen.add(accountId)) {
        ids.add(accountId);
      }
    }
    if (ids.isEmpty) return const <int>[];
    final primary = _primaryAccountId;
    if (primary != null &&
        primary != DeltaAccountDefaults.legacyId &&
        ids.contains(primary)) {
      return List<int>.unmodifiable(<int>[
        primary,
        ...ids.where((id) => id != primary),
      ]);
    }
    final contextAccountId = _context?.accountId;
    if (contextAccountId != null &&
        contextAccountId != DeltaAccountDefaults.legacyId &&
        ids.contains(contextAccountId)) {
      return List<int>.unmodifiable(<int>[
        contextAccountId,
        ...ids.where((id) => id != contextAccountId),
      ]);
    }
    return List<int>.unmodifiable(ids);
  }

  int? _resolveAccountIdForRequest(int? accountId) {
    if (!_useAccounts) {
      return DeltaAccountDefaults.singleContextId;
    }
    if (accountId == null) {
      return null;
    }
    if (accountId != DeltaAccountDefaults.legacyId) {
      return accountId;
    }
    return null;
  }

  String _selfJidForAddress(String? address) {
    final trimmed = address?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return deltaAnonUserJid;
    }
    return trimmed;
  }

  String? _selfJidForAccount(int? accountId) {
    final resolvedId = _resolveAccountIdForRequest(accountId);
    if (resolvedId == null) {
      return null;
    }
    final address = _accountAddresses[resolvedId];
    if (address == null || address.trim().isEmpty) {
      return null;
    }
    return _selfJidForAddress(address);
  }

  Future<_DeltaAccountSession?> _ensureSession({int? accountId}) async {
    final resolvedId = _resolveAccountIdForRequest(accountId);
    if (resolvedId == null) {
      throw const DeltaOperationException(
        'Delta account ID is required in accounts mode',
      );
    }
    final existing = _accountSessions[resolvedId];
    if (existing != null) {
      return existing;
    }
    if (_accounts != null && resolvedId == DeltaAccountDefaults.legacyId) {
      throw StateError('Legacy Delta account is not valid in accounts mode.');
    }
    if (_accounts == null) {
      final context = _context;
      if (context == null) {
        return null;
      }
      return await _registerSession(
        accountId: resolvedId,
        context: context,
        scheduleHydration: _contextOpened,
      );
    }
    return _ensureAccountSession(resolvedId);
  }

  Future<_DeltaAccountSession> _registerSession({
    required int accountId,
    required DeltaContextHandle context,
    bool scheduleHydration = _defaultScheduleAccountHydration,
  }) async {
    if (_accounts != null && accountId == DeltaAccountDefaults.legacyId) {
      throw StateError('Legacy Delta account is not valid in accounts mode.');
    }
    final existing = _accountSessions[accountId];
    if (existing != null) {
      return existing;
    }
    final consumer = _persistEvents
        ? DeltaEventConsumer(
            databaseBuilder: _databaseBuilder,
            core: DeltaContextEventCore(context, accountId: accountId),
            selfJidProvider: () => _selfJidForAccount(accountId),
            xmppSelfJidProvider: _xmppSelfJidProvider,
            emailEncryptionBetaEnabledForAddress: (_, address) {
              final normalized = normalizedAddressValue(address);
              return normalized != null &&
                  _emailEncryptionBetaEnabledByAddress[normalized] == true;
            },
            shouldDeferProjectionForEvent: _shouldDeferProjectionForEvent,
            onProjectionDeferred: _onProjectionDeferred,
            logger: _log,
            databaseOperationTracker: _trackDatabaseOperation,
          )
        : null;
    final session = _DeltaAccountSession(
      accountId: accountId,
      context: context,
      consumer: consumer,
    );
    if (scheduleHydration) {
      await _scheduleAccountAddressHydration(
        context: context,
        accountId: accountId,
      );
    }
    _requireNotLoggingOut();
    _accountSessions[accountId] = session;
    if (_ioRunning) {
      _attachEventSubscription(session);
    }
    return session;
  }

  Future<_DeltaAccountSession> _ensureAccountSession(int accountId) =>
      _accountSessionQueue.run(() async {
        _requireNotLoggingOut();
        final existing = _accountSessions[accountId];
        if (existing != null) {
          return existing;
        }
        return _openAccountSession(accountId);
      });

  Future<_DeltaAccountSession> _openAccountSession(int accountId) async {
    if (!_useAccounts) {
      final context = _context;
      if (context == null) {
        throw const DeltaOperationException('Delta context unavailable');
      }
      return _registerSession(
        accountId: DeltaAccountDefaults.singleContextId,
        context: context,
      );
    }
    final accounts = _accounts;
    if (accounts == null) {
      throw DeltaOperationException(
        'Delta accounts unavailable for account $accountId',
      );
    }
    final passphrase = _databasePassphrase;
    if (passphrase == null) {
      throw StateError('Transport not initialized');
    }
    final context = accounts.contextFor(accountId);
    var retained = false;
    try {
      await context.open(passphrase: passphrase);
      _requireNotLoggingOut();
      await EmailDeltaRuntime.applyRequiredCoreConfig(context);
      _requireNotLoggingOut();
      final session = await _registerSession(
        accountId: accountId,
        context: context,
      );
      retained = true;
      return session;
    } finally {
      if (!retained) {
        await context.close();
      }
    }
  }

  void _attachEventSubscription(
    _DeltaAccountSession session, {
    bool allowWhileBlocked = false,
  }) {
    if (_eventDeliveryBlocked && !allowWhileBlocked) {
      return;
    }
    if (_accounts != null) {
      _ensureAccountsEventSubscription(allowWhileBlocked: allowWhileBlocked);
      return;
    }
    if (_eventSubscriptions.containsKey(session.accountId)) {
      return;
    }
    final subscription = session.context.events().listen((event) {
      final scopedEvent = _deltaEventForAccount(
        event: event,
        accountId: session.accountId,
      );
      unawaited(
        _trackEventOperation(
          () => _handleEvent(event: scopedEvent, consumer: session.consumer),
        ),
      );
    });
    _eventSubscriptions[session.accountId] = subscription;
  }

  void _ensureAccountsEventSubscription({bool allowWhileBlocked = false}) {
    if (_eventDeliveryBlocked && !allowWhileBlocked) {
      return;
    }
    if (_accountsEventSubscription != null) {
      return;
    }
    final accounts = _accounts;
    if (accounts == null) {
      return;
    }
    _accountsEventSubscription = accounts.events().listen((event) {
      unawaited(_trackEventOperation(() => _handleAccountsEvent(event)));
    });
  }

  Future<void> _cancelAccountsEventSubscription() async {
    final subscription = _accountsEventSubscription;
    if (subscription == null) {
      return;
    }
    _accountsEventSubscription = null;
    await subscription.cancel();
  }

  int? _eventAccountId(DeltaCoreEvent event) {
    final accountId = event.accountId;
    if (accountId != null && accountId != DeltaAccountDefaults.legacyId) {
      return accountId;
    }
    return null;
  }

  Future<void> _handleAccountsEvent(DeltaCoreEvent event) async {
    if (_isGlobalAccountsEvent(event)) {
      await _handleEvent(event: event, consumer: null);
      return;
    }
    final accountId = _eventAccountId(event);
    if (accountId == null) {
      _log.fine('Delta event missing account id; skipping.');
      return;
    }
    final session = await _ensureSession(accountId: accountId);
    if (session == null) {
      _log.warning('Delta event for account $accountId without session.');
      return;
    }
    await _handleEvent(
      event: _deltaEventForAccount(
        event: event,
        accountId: accountId,
        preserveNativeAccountId: true,
      ),
      consumer: session.consumer,
    );
  }

  bool _isGlobalAccountsEvent(DeltaCoreEvent event) => switch (event.type) {
    DeltaEventCode.accountsBackgroundFetchDone ||
    DeltaEventCode.channelOverflow => true,
    _ => false,
  };

  Future<void> _handleEvent({
    required DeltaCoreEvent event,
    required DeltaEventConsumer? consumer,
  }) async {
    if (event.type == DeltaEventCode.error &&
        _configurationCompletions.containsKey(event.accountId)) {
      return;
    }
    try {
      final projected = consumer == null ? event : await consumer.handle(event);
      for (final listener in List.of(_eventListeners)) {
        listener(projected);
      }
    } on Exception catch (error, stackTrace) {
      _log.severe('Failed to handle Delta event', error, stackTrace);
    }
  }

  Future<List<_DeltaAccountSession>> _resolveSessions({int? accountId}) async {
    if (accountId != null) {
      final session = await _ensureSession(accountId: accountId);
      return session == null ? const [] : <_DeltaAccountSession>[session];
    }
    if (_accountSessions.isNotEmpty) {
      return _accountSessions.values.toList(growable: false);
    }
    final accounts = _accounts;
    if (accounts != null) {
      final sessions = <_DeltaAccountSession>[];
      for (final accountId in _singleSupportedAccountIds(
        await accounts.accountIds(),
      )) {
        sessions.add(await _ensureAccountSession(accountId));
      }
      return sessions;
    }
    final session = await _ensureSession(
      accountId: DeltaAccountDefaults.singleContextId,
    );
    return session == null ? const [] : <_DeltaAccountSession>[session];
  }

  Future<void> _clearSessions({DeltaContextHandle? additionalContext}) async {
    await _cancelAccountsEventSubscription();
    for (final subscription in _eventSubscriptions.values.toList(
      growable: false,
    )) {
      await subscription.cancel();
    }
    _eventSubscriptions.clear();
    final contexts = Set<DeltaContextHandle>.identity();
    for (final session in _accountSessions.values) {
      contexts.add(session.context);
    }
    if (additionalContext != null) {
      contexts.add(additionalContext);
    }
    _accountSessions.clear();
    await Future.wait(contexts.map((context) => context.close()));
  }

  Future<void> _removeSession(int accountId) async {
    final subscription = _eventSubscriptions.remove(accountId);
    if (subscription != null) {
      await subscription.cancel();
    }
    final session = _accountSessions.remove(accountId);
    await session?.context.close();
  }

  bool get _singleContextReady =>
      !_useAccounts &&
      _context != null &&
      _contextOpened &&
      _accountSessions.containsKey(DeltaAccountDefaults.singleContextId);

  bool get _accountsReady => _useAccounts && _accounts != null;

  Future<void> _ensureContextReady() async {
    _requireNotLoggingOut();
    final opening = _contextOpening;
    if (opening != null) {
      await opening;
      _requireNotLoggingOut();
      return;
    }
    if (_singleContextReady || _accountsReady) {
      return;
    }
    final task = _openContextReady();
    _contextOpening = task;
    try {
      await task;
      _requireNotLoggingOut();
    } finally {
      if (identical(_contextOpening, task)) {
        _contextOpening = null;
      }
    }
  }

  Future<void> _openContextReady() async {
    final prefix = _databasePrefix;
    final passphrase = _databasePassphrase;
    if (prefix == null || passphrase == null) {
      throw StateError('Transport not initialized');
    }
    if (_useAccounts) {
      await _openAccountsContext(prefix, passphrase);
      return;
    }
    await _openSingleContext(prefix, passphrase);
  }

  Future<void> _openSingleContext(String prefix, String passphrase) async {
    final databaseFile = await _deltaDatabaseFile(prefix);
    try {
      if (_context == null && !await databaseFile.exists()) {
        await _migrateLegacyAccountsStorageIfNeeded(
          prefix: prefix,
          passphrase: passphrase,
          databaseFile: databaseFile,
        );
      }
      _context ??= await _delta.createContext(
        databasePath: databaseFile.path,
        osName: Platform.operatingSystem,
      );
      if (!_contextOpened) {
        await _context!.open(passphrase: passphrase);
        await EmailDeltaRuntime.applyRequiredCoreConfig(_context!);
        _contextOpened = true;
      }
      _primaryAccountId ??= DeltaAccountDefaults.singleContextId;
      await _registerSession(
        accountId: DeltaAccountDefaults.singleContextId,
        context: _context!,
      );
    } on DeltaSafeException catch (error, stackTrace) {
      _log.warning(
        'Failed to open Delta context at ${databaseFile.path}',
        error,
        stackTrace,
      );
      final context = _context;
      _context = null;
      _contextOpened = false;
      await _clearSessions(additionalContext: context);
      rethrow;
    }
  }

  Future<void> _migrateLegacyAccountsStorageIfNeeded({
    required String prefix,
    required String passphrase,
    required File databaseFile,
  }) async {
    final accountsDirectory = await _accountsDirectory(prefix);
    if (!await _legacyAccountsDirectoryHasEntries(accountsDirectory)) {
      return;
    }

    DeltaAccountsHandle? accounts;
    DeltaContextHandle? sourceContext;
    DeltaContextHandle? targetContext;
    Directory? exportDirectory;
    var targetCreated = false;
    var migrated = false;
    try {
      accounts = await _delta.createAccounts(directory: accountsDirectory.path);
      final selected = await _selectLegacyAccountForSingleContextMigration(
        accounts: accounts,
        passphrase: passphrase,
      );
      if (selected == null) {
        throw const DeltaOperationException(
          'Legacy Delta accounts storage contains files but no accounts.',
        );
      }

      sourceContext = accounts.contextFor(selected.accountId);
      await sourceContext.open(passphrase: passphrase);
      exportDirectory = await _createLegacyMigrationExportDirectory(
        databaseFile,
      );
      final backupPassphrase = generateRandomString();
      final exportResult = await _runImexForContext(
        context: sourceContext,
        accountId: selected.accountId,
        mode: DeltaImexMode.exportBackup,
        path: exportDirectory.path,
        passphrase: backupPassphrase,
        timeout: const Duration(minutes: 5),
      );
      final backupPath = await _legacyMigrationBackupPath(
        exportDirectory: exportDirectory,
        exportResult: exportResult,
      );

      targetContext = await _delta.createContext(
        databasePath: databaseFile.path,
        osName: Platform.operatingSystem,
      );
      targetCreated = true;
      await targetContext.open(passphrase: passphrase);
      await _runImexForContext(
        context: targetContext,
        accountId: DeltaAccountDefaults.singleContextId,
        mode: DeltaImexMode.importBackup,
        path: backupPath,
        passphrase: backupPassphrase,
        timeout: const Duration(minutes: 5),
      );
      migrated = true;
      _log.info(
        'Migrated legacy Delta account ${selected.accountId} to direct '
        'single-context storage.',
      );
    } on EmailDeltaImexException catch (error) {
      throw DeltaOperationException(
        'Failed to migrate legacy Delta accounts storage: ${error.message}',
      );
    } finally {
      await targetContext?.close();
      await sourceContext?.close();
      await accounts?.dispose();
      await _deleteLegacyMigrationExportDirectory(exportDirectory);
      if (targetCreated && !migrated) {
        await _deleteDatabaseArtifacts(databaseFile);
      }
    }
  }

  Future<bool> _legacyAccountsDirectoryHasEntries(Directory directory) async {
    if (!await directory.exists()) {
      return false;
    }
    await for (final _ in directory.list(followLinks: false)) {
      return true;
    }
    return false;
  }

  Future<({int accountId, String? address})?>
  _selectLegacyAccountForSingleContextMigration({
    required DeltaAccountsHandle accounts,
    required String passphrase,
  }) async {
    final accountIds = <int>[];
    final seen = <int>{};
    for (final accountId in await accounts.accountIds()) {
      if (seen.add(accountId)) {
        accountIds.add(accountId);
      }
    }
    if (accountIds.isEmpty) {
      return null;
    }

    final candidates = <({int accountId, String? address})>[];
    for (final accountId in accountIds) {
      final context = accounts.contextFor(accountId);
      await context.open(passphrase: passphrase);
      candidates.add((
        accountId: accountId,
        address: await _configuredAddressForContext(context),
      ));
    }

    final expectedAddress = _singleContextMigrationAddress();
    if (expectedAddress != null) {
      final matching = candidates
          .where((candidate) => candidate.address == expectedAddress)
          .toList(growable: false);
      if (matching.length == 1) {
        return matching.single;
      }
      if (matching.length > 1) {
        throw DeltaOperationException(
          'Legacy Delta accounts storage has multiple accounts for '
          '$expectedAddress.',
        );
      }
    }

    if (candidates.length == 1) {
      final only = candidates.single;
      if (expectedAddress == null || only.address == null) {
        return only;
      }
    }

    final descriptions = candidates
        .map(
          (candidate) =>
              '${candidate.accountId}:${candidate.address ?? '<unknown>'}',
        )
        .join(',');
    throw DeltaOperationException(
      'Legacy Delta accounts storage is ambiguous for direct single-context '
      'migration. expectedAddress=${expectedAddress ?? '<unknown>'} '
      'candidates=$descriptions',
    );
  }

  Future<String?> _configuredAddressForContext(
    DeltaContextHandle context,
  ) async {
    final rawAddress = await context.getConfig(_deltaConfigKeyAddress);
    final normalized = normalizedAddressValue(rawAddress);
    if (normalized == null || normalized.isDeltaPlaceholderJid) {
      return null;
    }
    return normalized;
  }

  String? _singleContextMigrationAddress() {
    final primary = _accountAddresses[DeltaAccountDefaults.singleContextId];
    final normalizedPrimary = normalizedAddressValue(primary);
    if (normalizedPrimary != null && !normalizedPrimary.isDeltaPlaceholderJid) {
      return normalizedPrimary;
    }
    for (final address in _accountAddresses.values) {
      final normalized = normalizedAddressValue(address);
      if (normalized != null && !normalized.isDeltaPlaceholderJid) {
        return normalized;
      }
    }
    return null;
  }

  Future<Directory> _createLegacyMigrationExportDirectory(
    File databaseFile,
  ) async {
    final parent = databaseFile.parent;
    await parent.create(recursive: true);
    return parent.createTemp('${p.basename(databaseFile.path)}_migration_');
  }

  Future<String> _legacyMigrationBackupPath({
    required Directory exportDirectory,
    required EmailDeltaImexResult exportResult,
  }) async {
    for (final path in exportResult.exportedPaths) {
      if (await File(path).exists()) {
        return path;
      }
    }
    final files = <File>[];
    await for (final entity in exportDirectory.list(followLinks: false)) {
      if (entity is File) {
        files.add(entity);
      }
    }
    if (files.isEmpty) {
      throw const EmailDeltaImexException(
        'Delta backup export did not produce a backup file.',
      );
    }
    files.sort((a, b) => a.path.compareTo(b.path));
    return files.first.path;
  }

  Future<void> _deleteLegacyMigrationExportDirectory(
    Directory? directory,
  ) async {
    if (directory == null) {
      return;
    }
    try {
      final deleted = await deleteAppOwnedDirectoryTree(
        directory: directory,
        expectedPath: directory.path,
      );
      if (!deleted) {
        _log.warning(
          'Skipped legacy Delta migration cleanup for unexpected path '
          '${directory.path}',
        );
      }
    } on IOException catch (error, stackTrace) {
      _log.warning(
        'Failed to clean up legacy Delta migration directory ${directory.path}',
        error,
        stackTrace,
      );
    }
  }

  Future<EmailDeltaImexResult> _runImexForContext({
    required DeltaContextHandle context,
    required int accountId,
    required int mode,
    required String path,
    required Duration timeout,
    String? passphrase,
  }) async {
    final nativeContextId = context.nativeContextId;
    if (context.accountId == null
        ? accountId != DeltaAccountDefaults.singleContextId
        : accountId != context.accountId) {
      throw const EmailDeltaImexException('Unexpected import/export account.');
    }
    final exportedPaths = <String>[];
    final completer = Completer<EmailDeltaImexResult>();
    final subscription = context.events().listen(
      (event) {
        if (event.accountId != nativeContextId) {
          return;
        }
        final eventType = DeltaEventType.fromCode(event.type);
        switch (eventType) {
          case DeltaEventType.imexFileWritten:
            final path = event.data2Text?.trim();
            if (path != null && path.isNotEmpty) {
              exportedPaths.add(path);
            }
          case DeltaEventType.imexProgress:
            if (event.data1 == 1000) {
              if (!completer.isCompleted) {
                completer.complete(
                  EmailDeltaImexResult(
                    accountId: accountId,
                    exportedPaths: List<String>.unmodifiable(exportedPaths),
                  ),
                );
              }
            } else if (event.data1 == 0 && !completer.isCompleted) {
              completer.completeError(
                EmailDeltaImexException(
                  event.data2Text ??
                      event.data1Text ??
                      'Delta import/export failed.',
                ),
              );
            }
          default:
            break;
        }
      },
      onError: (Object _, StackTrace stackTrace) {
        if (!completer.isCompleted) {
          completer.completeError(
            const EmailDeltaImexException(
              'Delta import/export event stream failed.',
            ),
            stackTrace,
          );
        }
      },
    );
    try {
      await context.startImex(mode: mode, path: path, passphrase: passphrase);
      return await completer.future.timeout(timeout);
    } on TimeoutException {
      await context.stopOngoingProcess();
      throw const EmailDeltaImexTimeoutException();
    } finally {
      await subscription.cancel();
    }
  }

  Future<void> _openAccountsContext(String prefix, String passphrase) async {
    DeltaAccountsHandle? accounts;
    try {
      await _stageReleasedAccount(prefix, passphrase);
      accounts = await _createAccounts(prefix);
      await _finishReleasedAccountRelocation(prefix, passphrase, accounts);
      _accounts = accounts;
    } on DeltaSafeException catch (error, stackTrace) {
      _log.warning('Delta accounts unavailable', error, stackTrace);
      rethrow;
    } finally {
      if (!identical(_accounts, accounts)) await accounts?.dispose();
    }
  }

  Future<void> _teardownContext() async {
    final opening = _contextOpening;
    if (opening != null) {
      try {
        await opening;
      } on EmailDeltaStorageRelocationCancelledException {
        _log.fine('Email storage relocation cancelled during teardown.');
      }
    }
    await _accountSessionQueue.run(() async {
      await _clearSessions(additionalContext: _context);
      _ioRunning = false;
      _contextOpened = false;
      _context = null;
      _accountAddresses.clear();
      _primaryAccountId = null;
      if (_accounts != null) {
        await _accounts!.dispose();
        _accounts = null;
      }
    });
  }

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
  }) => _prepareSubmission(() async {
    _validateOutgoingSubject(subject);
    final session = await _ensureSession(accountId: accountId);
    if (session == null) {
      throw StateError('Transport not initialized');
    }
    final context = session.context;
    final resolvedAccountId = session.accountId;
    final coreSubject = subjectForDeltaCore(subject);
    final beforeSubmit = _beforeSubmission(session, authorizeSubmission);
    Future<int> send() => context.sendText(
      chatId: chatId,
      message: body,
      subject: coreSubject,
      html: htmlBody,
      replyToRfc724Mid: replyToRfc724Mid,
      allowAutomaticThreading: allowAutomaticThreading,
      forcePlaintext: forcePlaintext,
      skipAutocrypt: skipAutocrypt,
      beforeSubmit: beforeSubmit,
    );
    if (!_persistEvents) return _submitToCore(send);
    final chat = await _requireReadyOutgoingChat(
      chatId: chatId,
      accountId: resolvedAccountId,
      context: context,
    );
    return _sendAndRecordOutgoing(
      localChatId: chat.chatId,
      session: session,
      chatId: chatId,
      accountId: resolvedAccountId,
      send: send,
      quotingStanzaId: quotingStanzaId,
      shareId: shareId,
    );
  });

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
  }) => _sendAttachment(
    chatId: chatId,
    attachment: attachment,
    subject: subject,
    shareId: shareId,
    captionOverride: captionOverride,
    htmlCaption: htmlCaption,
    quotingStanzaId: quotingStanzaId,
    replyToRfc724Mid: replyToRfc724Mid,
    allowAutomaticThreading: allowAutomaticThreading,
    accountId: accountId,
    forcePlaintext: forcePlaintext,
    skipAutocrypt: skipAutocrypt,
    authorizeSubmission: authorizeSubmission,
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
  }) {
    if (!method.isMeetingSchedulingMethod) {
      throw ArgumentError.value(method, 'method', 'Unsupported iTIP method');
    }
    return _sendAttachment(
      chatId: chatId,
      attachment: attachment,
      subject: subject,
      shareId: shareId,
      captionOverride: captionOverride,
      htmlCaption: htmlCaption,
      quotingStanzaId: quotingStanzaId,
      quotedMessageId: quotedMessageId,
      replyToRfc724Mid: replyToRfc724Mid,
      allowAutomaticThreading: allowAutomaticThreading,
      accountId: accountId,
      forcePlaintext: forcePlaintext,
      skipAutocrypt: skipAutocrypt,
      authorizeSubmission: authorizeSubmission,
      trustedMimeType:
          'text/calendar; method=${method.icsValue}; charset=UTF-8; component=VEVENT',
    );
  }

  Future<EmailSubmissionResult> _sendAttachment({
    required int chatId,
    required EmailAttachment attachment,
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
    String? trustedMimeType,
  }) => _prepareSubmission(() async {
    _validateOutgoingSubject(subject);
    final session = await _ensureSession(accountId: accountId);
    if (session == null) {
      throw StateError('Transport not initialized');
    }
    final context = session.context;
    final resolvedAccountId = session.accountId;
    final coreSubject = subjectForDeltaCore(subject);
    final sanitizedFileName = sanitizeEmailAttachmentFilename(
      attachment.fileName,
      fallbackPath: attachment.path,
    );
    final sanitizedMimeType =
        trustedMimeType ?? sanitizeEmailMimeType(attachment.mimeType);
    final beforeSubmit = _beforeSubmission(session, authorizeSubmission);
    Future<int> send() => context.sendFileMessage(
      chatId: chatId,
      viewType: _viewTypeFor(attachment),
      filePath: attachment.path,
      fileName: sanitizedFileName,
      mimeType: sanitizedMimeType,
      text: attachment.caption,
      subject: coreSubject,
      html: htmlCaption,
      quotedMessageId: quotedMessageId,
      replyToRfc724Mid: replyToRfc724Mid,
      allowAutomaticThreading: allowAutomaticThreading,
      forcePlaintext: forcePlaintext,
      skipAutocrypt: skipAutocrypt,
      beforeSubmit: beforeSubmit,
    );
    if (!_persistEvents) return _submitToCore(send);
    final chat = await _requireReadyOutgoingChat(
      chatId: chatId,
      accountId: resolvedAccountId,
      context: context,
    );
    return _sendAndRecordOutgoing(
      localChatId: chat.chatId,
      session: session,
      chatId: chatId,
      accountId: resolvedAccountId,
      send: send,
      quotingStanzaId: quotingStanzaId,
      shareId: shareId,
    );
  });

  @override
  Future<int> createContact({
    required String address,
    String? displayName,
    int? accountId,
  }) async {
    final session = await _ensureSession(accountId: accountId);
    if (session == null) {
      throw StateError('Transport not initialized');
    }
    final context = session.context;
    final trimmedAddress = address.trim();
    final trimmedDisplayName = displayName?.trim();
    final existing = await context.lookupContactIdByAddress(trimmedAddress);
    if (existing != null) {
      return existing;
    }
    return context.createContact(
      address: trimmedAddress,
      displayName: trimmedDisplayName?.isNotEmpty == true
          ? trimmedDisplayName!
          : trimmedAddress,
    );
  }

  @override
  Future<int> ensureChatForAddress({
    required String address,
    String? displayName,
    int? accountId,
  }) async {
    final session = await _ensureSession(accountId: accountId);
    if (session == null) {
      throw StateError('Transport not initialized');
    }
    final context = session.context;
    final trimmedAddress = address.trim();
    final trimmedDisplayName = displayName?.trim();
    final contactId = await createContact(
      address: trimmedAddress,
      displayName: trimmedDisplayName,
      accountId: session.accountId,
    );
    final chatId = await context.createChatByContactId(contactId);
    final remote = await context.getChat(chatId);
    if (remote == null ||
        remote.id != chatId ||
        remote.type != DeltaChatType.single ||
        !sameNormalizedAddressValue(remote.contactAddress, trimmedAddress)) {
      throw const DeltaStateException(
        'Email recipient did not match the requested address.',
      );
    }
    if (!_persistEvents) {
      return chatId;
    }
    await _ensureChat(chatId, accountId: session.accountId, context: context);
    return chatId;
  }

  Future<Chat> _requireReadyOutgoingChat({
    required int chatId,
    required int accountId,
    required DeltaContextHandle context,
  }) async {
    final chat = await _ensureChat(
      chatId,
      accountId: accountId,
      context: context,
    );
    if (normalizedAddressValue(_selfJidForAccount(accountId)) == null) {
      await _hydrateAccountAddressFromCore(
        context: context,
        accountId: accountId,
      );
    }
    _resolveOutgoingSenderJid(chat: chat, accountId: accountId);
    return chat;
  }

  Future<EmailSubmissionResult> _sendAndRecordOutgoing({
    required String localChatId,
    required _DeltaAccountSession session,
    required int chatId,
    required int accountId,
    required Future<int> Function() send,
    String? quotingStanzaId,
    String? shareId,
  }) async {
    final result = await _submitToCore(send);
    if (result is! EmailSubmissionAccepted) return result;
    return _recordAcceptedSubmission(result, () async {
      await session.consumer?.hydrateSubmittedMessage(
        messageId: result.messageId,
        nativeChatId: chatId,
        localChatId: localChatId,
      );
      final db = await _databaseBuilder();
      if (shareId != null) {
        await db.insertMessageCopy(
          shareId: shareId,
          dcMsgId: result.messageId,
          dcChatId: chatId,
          dcAccountId: accountId,
        );
      }
      if (quotingStanzaId != null) {
        await _patchOutgoingQuote(
          db: db,
          msgId: result.messageId,
          accountId: accountId,
          chatId: chatId,
          quotingStanzaId: quotingStanzaId,
        );
      }
    });
  }

  Future<EmailSubmissionResult> _prepareSubmission(
    Future<EmailSubmissionResult> Function() prepare,
  ) async {
    try {
      return await prepare();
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
    }
  }

  Future<void> Function()? _beforeSubmission(
    _DeltaAccountSession session,
    Future<bool> Function(int accountId)? authorize,
  ) {
    if (authorize == null) return null;
    final accountId = session.accountId;
    final expected = _selfJidForAccount(accountId);
    return () async {
      bool current() =>
          _logoutCancellation == null &&
          _disposal == null &&
          identical(_accountSessions[accountId], session) &&
          sameEmailDeliveryAddress(expected, _selfJidForAccount(accountId));
      if (!current()) {
        throw const EmailServiceExternalSendingUnavailableException();
      }
      final context = session.context;
      final String? before;
      final String? address;
      final String? configured;
      try {
        before = await context.getConfig(_deltaConfigKeyAddress);
        if (!await authorize(accountId) || !current()) {
          throw const EmailServiceExternalSendingUnavailableException();
        }
        address = await context.getConfig(_deltaConfigKeyAddress);
        configured = await context.getConfig('configured_addr');
      } on DeltaSafeException {
        throw const EmailServiceExternalSendingUnavailableException();
      }
      if (!current() ||
          !context.isConfigured ||
          !sameNormalizedAddressValue(expected, address) ||
          !sameEmailDeliveryAddress(before, address) ||
          (configured != null &&
              configured.isNotEmpty &&
              !sameEmailDeliveryAddress(address, configured))) {
        throw const EmailServiceExternalSendingUnavailableException();
      }
    };
  }

  Future<EmailSubmissionResult> _submitToCore(
    Future<int> Function() send,
  ) async {
    try {
      return EmailSubmissionAccepted(messageId: await send());
    } on EmailServiceExternalSendingUnavailableException catch (error) {
      return EmailSubmissionNotSubmitted(error);
    } on DeltaAllocationException catch (error) {
      return EmailSubmissionNotSubmitted(error);
    } on DeltaStateException catch (error) {
      return EmailSubmissionNotSubmitted(error);
    } on DeltaSafeException catch (error) {
      return EmailSubmissionUnknown(error);
    } on FileSystemException catch (error) {
      return EmailSubmissionUnknown(error);
    } on SqliteException catch (error) {
      return EmailSubmissionUnknown(error);
    } on FormatException catch (error) {
      return EmailSubmissionUnknown(error);
    } on TimeoutException catch (error) {
      return EmailSubmissionUnknown(error);
    }
  }

  Future<EmailSubmissionAccepted> _recordAcceptedSubmission(
    EmailSubmissionAccepted result,
    Future<void> Function() record,
  ) async {
    try {
      await record();
      return result;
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
    }
    return result.withLocalPersistenceFailure();
  }

  Future<void> _patchOutgoingQuote({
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

  String _resolveOutgoingSenderJid({
    required Chat chat,
    required int accountId,
  }) {
    final accountSender = _selfJidForAccount(accountId);
    final normalizedAccountSender = normalizedAddressValue(accountSender);
    final chatAccountJid = normalizedAddressValue(chat.accountJid);
    if (normalizedAccountSender == null ||
        normalizedAccountSender.isDeltaPlaceholderJid ||
        chatAccountJid == null ||
        !sameNormalizedAddressValue(chatAccountJid, normalizedAccountSender)) {
      throw StateError('Email chat account identity is unavailable.');
    }
    return normalizedAccountSender;
  }

  Future<Chat> _ensureChat(
    int chatId, {
    int? accountId,
    DeltaContextHandle? context,
  }) async {
    final db = await _databaseBuilder();
    final resolvedAccountId = _resolveAccountIdForRequest(accountId);
    if (resolvedAccountId == null) {
      throw StateError('Delta account is unavailable');
    }
    final existingMapping = await db.getChatByDeltaChatId(
      chatId,
      accountId: resolvedAccountId,
    );
    final session = context == null
        ? await _ensureSession(accountId: resolvedAccountId)
        : null;
    final resolvedContext = context ?? session?.context;
    if (resolvedContext == null) {
      throw StateError('Transport not initialized');
    }
    final remote = await resolvedContext.getChat(chatId);
    final accountJid = normalizedAddressValue(
      _selfJidForAccount(resolvedAccountId),
    );
    final peerJid = normalizedAddressValue(remote?.contactAddress);
    if (accountJid == null || accountJid.isDeltaPlaceholderJid) {
      throw StateError('Delta account has no validated sender address.');
    }
    if (peerJid == null || peerJid.isDeltaPlaceholderJid) {
      throw StateError('Delta direct chat has no validated remote address.');
    }
    if (_mapChatType(remote?.type) != ChatType.chat) {
      throw StateError('Delta group chats are not supported.');
    }
    final chat = await db.ensureDirectChat(
      accountJid: accountJid,
      peerJid: peerJid,
      transport: MessageTransport.email,
      lastChangeTimestamp: DateTime.fromMillisecondsSinceEpoch(0),
    );
    if (existingMapping != null && existingMapping.chatId != chat.chatId) {
      throw StateError(
        'Delta chat $chatId is mapped to a different account conversation.',
      );
    }
    final title = chat.isSelfChat
        ? ChatLabelExtension.defaultSelfTitle
        : remote?.contactName?.trim().isNotEmpty == true
        ? remote!.contactName!.trim()
        : remote?.name?.trim().isNotEmpty == true
        ? remote!.name!.trim()
        : peerJid;
    final updated = chat.copyWith(
      title: title,
      contactID: peerJid,
      contactJid: peerJid,
      emailAddress: peerJid,
      emailFromAddress: accountJid,
      deltaChatId: chatId,
    );
    if (updated != chat) {
      await db.updateChat(
        chatId: chat.chatId,
        changes: ChatsCompanion(
          title: Value(title),
          contactID: Value(peerJid),
          contactJid: Value(peerJid),
          emailAddress: Value(peerJid),
          emailFromAddress: Value(accountJid),
          deltaChatId: Value(chatId),
        ),
      );
    }
    await db.upsertEmailChatAccount(
      chatId: updated.chatId,
      deltaAccountId: resolvedAccountId,
      deltaChatId: chatId,
    );
    return updated;
  }

  Future<File> _deltaDatabaseFile(String prefix) async {
    final builder = _deltaDatabaseFileBuilder;
    if (builder != null) {
      return builder(prefix);
    }
    return _defaultDatabaseFile(prefix);
  }

  static Future<File> _defaultDatabaseFile(String prefix) =>
      dbFileFor('${normalizeAppOwnedPathSegment(prefix)}_email');

  static List<File> _databaseFiles(File databaseFile) => [
    databaseFile,
    File('${databaseFile.path}-wal'),
    File('${databaseFile.path}-shm'),
    File('${databaseFile.path}-journal'),
  ];

  static Future<bool> hasStorageArtifacts(String databasePrefix) async =>
      _hasStorageArtifacts(await _defaultDatabaseFile(databasePrefix));

  static Future<bool> _hasStorageArtifacts(File databaseFile) async {
    final paths = {
      for (final entity in [
        ..._databaseFiles(databaseFile),
        ..._accountDirectories(databaseFile),
      ])
        entity.path,
    };
    await for (final entry in databaseFile.parent.list(followLinks: false)) {
      if (paths.contains(entry.path)) return true;
    }
    return false;
  }

  Future<void> _deleteDatabaseArtifacts(File databaseFile) async {
    for (final candidate in _databaseFiles(databaseFile)) {
      try {
        final deleted = await deleteAppOwnedFile(
          file: candidate,
          expectedPath: candidate.path,
        );
        if (!deleted) {
          _log.warning(
            'Skipped Delta database artifact cleanup for unexpected path ${candidate.path}',
          );
        }
      } on IOException catch (error, stackTrace) {
        _log.warning(
          'Failed to delete Delta database artifact ${candidate.path}',
          error,
          stackTrace,
        );
      }
    }
  }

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

  ChatType _mapChatType(int? type) {
    switch (type) {
      case DeltaChatType.group:
      case DeltaChatType.mailingList:
      case DeltaChatType.outBroadcast:
      case DeltaChatType.inBroadcast:
        return ChatType.groupChat;
      default:
        return ChatType.chat;
    }
  }

  int _viewTypeFor(EmailAttachment attachment) {
    if (attachment.isGif) return DeltaMessageType.gif;
    if (attachment.isImage) return DeltaMessageType.image;
    if (attachment.isVideo) return DeltaMessageType.video;
    if (attachment.isAudio) return DeltaMessageType.audio;
    return DeltaMessageType.file;
  }

  Future<DeltaAccountsHandle> _createAccounts(String prefix) async {
    final directory = await _accountsDirectory(prefix);
    final parent = directory.parent;
    if (parent.path != directory.path) {
      await parent.create(recursive: true);
    }
    Future<void> logAccountsDirState(String reason) async {
      final entries = <String>[];
      if (await directory.exists()) {
        await for (final entity in directory.list()) {
          entries.add(p.basename(entity.path));
        }
      }
      _log.warning(
        'Delta accounts initialization failed during $reason '
        '(dirExists=${await directory.exists()}, contents=$entries)',
      );
    }

    try {
      return await _delta.createAccounts(directory: directory.path);
    } on DeltaSafeException catch (error, stackTrace) {
      await logAccountsDirState('initial create');
      _log.warning(
        'Failed to open Delta accounts at ${directory.path}',
        error,
        stackTrace,
      );
      rethrow;
    }
  }

  Future<Directory> _accountsDirectory(String prefix) async {
    final databaseFile = await _deltaDatabaseFile(prefix);
    return Directory('${databaseFile.path}.accounts');
  }

  static List<Directory> _accountDirectories(File databaseFile) => [
    Directory('${databaseFile.path}.accounts'),
    Directory('${databaseFile.path}.accounts-staging'),
    Directory('${databaseFile.path}.accounts-empty'),
    Directory('${databaseFile.path}.accounts-released'),
    Directory('${databaseFile.path}-blobs'),
  ];

  Future<void> _resetAccountsStorage(String prefix) async {
    final databaseFile = await _deltaDatabaseFile(prefix);
    for (final directory in _accountDirectories(databaseFile)) {
      try {
        final deleted = await deleteAppOwnedDirectoryTree(
          directory: directory,
          expectedPath: directory.path,
        );
        if (!deleted) {
          _log.warning(
            'Skipped Delta accounts cleanup for unexpected path ${directory.path}',
          );
        }
      } on IOException catch (error, stackTrace) {
        _log.warning(
          'Failed to delete Delta accounts directory ${directory.path}',
          error,
          stackTrace,
        );
      }
    }
    await _deleteDatabaseArtifacts(databaseFile);
    if (await _hasStorageArtifacts(databaseFile)) {
      throw const FileSystemException('Incomplete Delta storage cleanup');
    }
  }

  @override
  Future<void> deleteStorageArtifacts({String? databasePrefix}) async {
    final explicitPrefix = databasePrefix?.trim();
    final normalizedExplicitPrefix = tryNormalizeAppOwnedPathSegment(
      explicitPrefix,
    );
    if (explicitPrefix != null &&
        explicitPrefix.isNotEmpty &&
        normalizedExplicitPrefix == null) {
      _log.warning(
        'Ignoring invalid explicit Delta database prefix during storage cleanup.',
      );
    }
    final rawPrefix = normalizedExplicitPrefix ?? _databasePrefix;
    final normalizedPrefix = tryNormalizeAppOwnedPathSegment(rawPrefix);
    if (rawPrefix != null && rawPrefix.isNotEmpty && normalizedPrefix == null) {
      _log.warning(
        'Skipping Delta storage cleanup for invalid database prefix.',
      );
      return;
    }
    if (normalizedPrefix == null) {
      return;
    }
    await _resetAccountsStorage(normalizedPrefix);
  }

  @override
  Future<bool> blockContact(String address, {int? accountId}) =>
      _setAddressBlocked(address, accountId: accountId, blocked: true);

  @override
  Future<bool> unblockContact(String address, {int? accountId}) =>
      _setAddressBlocked(address, accountId: accountId, blocked: false);

  Future<bool> _setAddressBlocked(
    String address, {
    required int? accountId,
    required bool blocked,
  }) async {
    final normalized = normalizedAddressValueOrEmpty(address);
    if (!normalized.isValidEmailAddress) return false;
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) return false;
    final states = context.addressBlockStates(normalized);
    if (states.isEmpty && blocked) {
      final id = await context.createContact(
        address: normalized,
        displayName: normalized,
      );
      await context.blockContact(id);
    } else {
      final changes = states.entries.where((entry) => entry.value != blocked);
      if (changes.isEmpty) return true;
      for (final entry in changes) {
        if (blocked) {
          await context.blockContact(entry.key);
        } else {
          await context.unblockContact(entry.key);
        }
      }
    }
    final result = context.addressBlockStates(normalized);
    return (!blocked || result.isNotEmpty) &&
        result.values.every((value) => value == blocked);
  }

  @override
  Future<bool> markNoticedChat(int chatId, {int? accountId}) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return false;
    }
    return context.markNoticedChat(chatId);
  }

  @override
  Future<bool> markSeenMessages(List<int> messageIds, {int? accountId}) async {
    if (messageIds.isEmpty) return true;
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return false;
    }
    return context.markSeenMessages(messageIds);
  }

  @override
  Future<DeltaFreshMessageCount> getFreshMessageCountSafe(
    int chatId, {
    int? accountId,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return const DeltaFreshMessageCount.unsupported();
    }
    return context.getFreshMessageCountSafe(chatId);
  }

  @override
  Future<List<DeltaChatlistEntry>> getChatlist({
    int flags = 0,
    int? accountId,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return const <DeltaChatlistEntry>[];
    }
    return context.getChatlist(flags: flags);
  }

  @override
  Future<DeltaChat?> getChat(int chatId, {int? accountId}) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return null;
    }
    return context.getChat(chatId);
  }

  @override
  Future<Map<int, List<int>>> getUnreadMessageIdsByChat({
    required int accountId,
    int? chatId,
    String? senderAddress,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    if (session == null) {
      throw DeltaOperationException('Unread mailbox unavailable');
    }
    return session.context.getUnreadMessageIdsByChat(
      chatId: chatId,
      senderAddress: senderAddress,
    );
  }

  @override
  Future<List<int>> getFreshMessageIds({int? accountId}) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return const <int>[];
    }
    return context.getFreshMessageIds();
  }

  @override
  Future<String> fetchMailboxHistory({
    required int accountId,
    required Map<String, Object?> request,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    if (session == null || session.accountId != accountId) {
      throw const DeltaStateException('Mailbox unavailable');
    }
    return session.context.fetchMailboxHistory(request);
  }

  @override
  Future<String> fetchInboxHistoryPage({
    required int accountId,
    required int limit,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    if (session == null || session.accountId != accountId) {
      throw const DeltaStateException('Inbox history account unavailable');
    }
    return session.context.fetchInboxHistoryPage(limit);
  }

  @override
  Future<int> maxMessageId({int? accountId}) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return 0;
    }
    return context.maxMessageId();
  }

  @override
  Future<List<int>> messageIdsAfter({
    required int afterId,
    required int limit,
    int? accountId,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      throw StateError('Delta context is unavailable.');
    }
    return context.messageIdsAfter(afterId: afterId, limit: limit);
  }

  @override
  Future<bool> canDeleteMessages(
    List<int> messageIds, {
    required int accountId,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    return context != null && await context.canDeleteMessages(messageIds);
  }

  @override
  Future<bool> deleteMessages(List<int> messageIds, {int? accountId}) async {
    if (messageIds.isEmpty) return true;
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return false;
    }
    return context.deleteMessages(messageIds);
  }

  @override
  Future<List<int>> getChatMessageIds({
    required int chatId,
    int? beforeMessageId,
    int? accountId,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return const <int>[];
    }
    if (beforeMessageId == null) {
      return context.getChatMessageIds(chatId: chatId);
    }
    return context.getChatMessageIds(
      chatId: chatId,
      beforeMessageId: beforeMessageId,
    );
  }

  @override
  Future<void> hydrateMessages(List<int> messageIds, {int? accountId}) async {
    if (messageIds.isEmpty) return;
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final consumer = session?.consumer;
    if (consumer == null) {
      return;
    }
    const batchSize = 8;
    for (var index = 0; index < messageIds.length; index += batchSize) {
      final chunk = messageIds.skip(index).take(batchSize).toList();
      await Future.wait(chunk.map(consumer.hydrateMessage));
    }
  }

  @override
  Future<bool> setChatVisibility({
    required int chatId,
    required int visibility,
    int? accountId,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return false;
    }
    return context.setChatVisibility(chatId: chatId, visibility: visibility);
  }

  @override
  Future<bool> downloadFullMessage(int messageId, {int? accountId}) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return false;
    }
    return context.downloadFullMessage(messageId);
  }

  @override
  Future<bool> resendMessages(
    List<int> messageIds, {
    int? accountId,
    Future<bool> Function(int accountId)? authorizeSubmission,
  }) async {
    if (messageIds.isEmpty) return true;
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    if (session == null) return false;
    return session.context.resendMessages(
      messageIds,
      beforeSubmit: _beforeSubmission(session, authorizeSubmission),
    );
  }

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
  }) => _prepareSubmission(() async {
    _validateOutgoingSubject(subject);
    final session = await _ensureSession(accountId: accountId);
    if (session == null) {
      throw StateError('Transport not initialized');
    }
    final context = session.context;
    final resolvedAccountId = session.accountId;
    if (!_persistEvents) {
      return _submitToCore(
        () => context.sendTextWithQuote(
          chatId: chatId,
          message: body,
          quotedMessageId: quotedMessageId,
          subject: subjectForDeltaCore(subject),
          html: htmlBody,
          forcePlaintext: forcePlaintext,
          skipAutocrypt: skipAutocrypt,
        ),
      );
    }
    final chat = await _requireReadyOutgoingChat(
      chatId: chatId,
      accountId: resolvedAccountId,
      context: context,
    );
    final coreSubject = subjectForDeltaCore(subject);
    return _sendAndRecordOutgoing(
      localChatId: chat.chatId,
      session: session,
      chatId: chatId,
      accountId: resolvedAccountId,
      send: () => context.sendTextWithQuote(
        chatId: chatId,
        message: body,
        quotedMessageId: quotedMessageId,
        subject: coreSubject,
        html: htmlBody,
        forcePlaintext: forcePlaintext,
        skipAutocrypt: skipAutocrypt,
      ),
      quotingStanzaId: quotedStanzaId,
    );
  });

  void _validateOutgoingSubject(String? subject) {
    if (!isEmailSubjectWithinLimit(subject)) {
      throw const FormatException(
        'The email subject exceeds its UTF-8 byte limit.',
      );
    }
  }

  @override
  Future<int?> getReplyParentId(int messageId, {required int accountId}) async {
    await _ensureContextReady();
    if (accountId <= DeltaAccountDefaults.legacyId ||
        (!_useAccounts && accountId != DeltaAccountDefaults.singleContextId)) {
      return null;
    }
    final session = await _ensureSession(accountId: accountId);
    if (session == null || session.accountId != accountId) return null;
    return session.context.getReplyParentId(messageId);
  }

  @override
  Future<DeltaQuotedMessage?> getQuotedMessage(
    int messageId, {
    int? accountId,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return null;
    }
    return context.getQuotedMessage(messageId);
  }

  @override
  Future<bool> setDraft({
    required int chatId,
    DeltaMessage? message,
    int? accountId,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return false;
    }
    return context.setDraft(chatId: chatId, message: message);
  }

  @override
  Future<DeltaMessage?> getDraft(int chatId, {int? accountId}) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return null;
    }
    return context.getDraft(chatId);
  }

  @override
  Future<DeltaMessage?> getMessage(int messageId, {int? accountId}) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return null;
    }
    return context.getMessage(messageId);
  }

  @override
  Future<DeltaMessageStatus?> getMessageStatus(
    int messageId, {
    int? accountId,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return null;
    }
    return context.getMessageStatus(messageId);
  }

  @override
  Future<List<DeltaMessage>> getMessages(
    List<int> messageIds, {
    int? accountId,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return const <DeltaMessage>[];
    }
    final messages = <DeltaMessage>[];
    for (final messageId in messageIds) {
      try {
        final message = await context.getMessage(messageId);
        if (message != null) {
          messages.add(message);
        }
      } on Exception catch (error, stackTrace) {
        _log.fine(
          'Skipping unreadable Delta message $messageId in bulk fetch.',
          error,
          stackTrace,
        );
      }
    }
    return messages;
  }

  @override
  Future<List<DeltaMessageStatus>> getMessageStatuses(
    List<int> messageIds, {
    int? accountId,
  }) async {
    if (messageIds.isEmpty) return const <DeltaMessageStatus>[];
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return const <DeltaMessageStatus>[];
    }
    final statuses = <DeltaMessageStatus>[];
    for (final messageId in messageIds) {
      try {
        final status = await context.getMessageStatus(messageId);
        if (status != null) {
          statuses.add(status);
        }
      } on Exception catch (error, stackTrace) {
        _log.fine(
          'Skipping unreadable Delta message status $messageId in bulk fetch.',
          error,
          stackTrace,
        );
      }
    }
    return statuses;
  }

  @override
  Future<String?> getMessageMimeHeaders(int messageId, {int? accountId}) async {
    if (messageId <= _deltaMessageIdUnset) return null;
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) return null;
    return context.getMessageMimeHeaders(messageId);
  }

  @override
  Future<DeltaOriginalRecipients?> getMessageOriginalRecipients(
    int messageId, {
    int? accountId,
  }) async {
    if (messageId <= _deltaMessageIdUnset) return null;
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) return null;
    return context.getMessageOriginalRecipients(messageId);
  }

  @override
  Future<String?> getMessageReplyHeaders(
    int messageId, {
    required int accountId,
  }) async {
    if (messageId <= _deltaMessageIdUnset ||
        accountId <= DeltaAccountDefaults.legacyId ||
        (!_useAccounts && accountId != DeltaAccountDefaults.singleContextId)) {
      return null;
    }
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    if (session == null || session.accountId != accountId) return null;
    return session.context.getMessageReplyHeaders(messageId);
  }

  @override
  Future<String?> getMessageRfc724Mid(int messageId, {int? accountId}) async {
    if (messageId <= _deltaMessageIdUnset) return null;
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) return null;
    return context.getMessageRfc724Mid(messageId);
  }

  @override
  Future<List<int>> getMessageIdsByRfc724Mid(
    int messageId, {
    int? accountId,
  }) async {
    if (messageId <= _deltaMessageIdUnset) return const <int>[];
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) return const <int>[];
    return context.getMessageIdsByRfc724Mid(messageId);
  }

  @override
  Future<Map<String, Object?>> getProviderSpamState(
    int messageId, {
    required int accountId,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      throw DeltaOperationException('Email account is unavailable');
    }
    return context.getProviderSpamState(messageId);
  }

  @override
  Future<List<Map<String, Object?>>> getProviderSpamStates({
    required int afterMessageId,
    required int limit,
    required int accountId,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      throw DeltaOperationException('Email account is unavailable');
    }
    return context.getProviderSpamStates(
      afterMessageId: afterMessageId,
      limit: limit,
    );
  }

  @override
  Future<void> queueProviderSpamMove(
    int messageId, {
    required int accountId,
    required bool spam,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      throw DeltaOperationException('Email account is unavailable');
    }
    await context.queueProviderSpamMove(messageId, spam: spam);
  }

  @override
  Future<String?> getMessageInfo(int messageId, {int? accountId}) async {
    if (messageId <= _deltaMessageIdUnset) return null;
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) return null;
    return context.getMessageInfo(messageId);
  }

  @override
  Future<String?> getMessageDebugInfo(int messageId, {int? accountId}) async {
    if (messageId <= _deltaMessageIdUnset) return null;
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) return null;
    return context.getMessageDebugInfo(messageId);
  }

  @override
  Future<String?> getMessageFullHtml(int messageId, {int? accountId}) async {
    if (messageId <= _deltaMessageIdUnset) return null;
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) return null;
    return context.getMessageFullHtml(messageId);
  }

  @override
  Future<DeltaMessageRfc822Body?> getMessageRfc822Body(
    int messageId, {
    int? accountId,
  }) async {
    if (messageId <= _deltaMessageIdUnset) return null;
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) return null;
    return context.readEmailBody(messageId);
  }

  @override
  Future<List<int>> getContactIds({
    int flags = 0,
    String? query,
    int? accountId,
  }) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return const <int>[];
    }
    return context.getContactIds(flags: flags, query: query);
  }

  @override
  Future<List<int>> getBlockedContactIds({int? accountId}) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return const <int>[];
    }
    return context.getBlockedContactIds();
  }

  @override
  Future<bool> deleteContact(int contactId, {int? accountId}) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return false;
    }
    return context.deleteContact(contactId);
  }

  @override
  Future<DeltaContact?> getContact(int contactId, {int? accountId}) async {
    await _ensureContextReady();
    final session = await _ensureSession(accountId: accountId);
    final context = session?.context;
    if (context == null) {
      return null;
    }
    return context.getContact(contactId);
  }
}
