// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'package:axichat/src/xmpp/message/account_mam_query_gate.dart';

import 'package:drift/isolate.dart' show DriftRemoteException;
import 'package:sqlite3/sqlite3.dart' show SqliteException;
import 'package:axichat/src/common/hosted_endpoint_config.dart';
import 'dart:collection';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:axichat/main.dart';
import 'package:axichat/src/common/startup/android_messaging_runtime.dart';
import 'package:flutter/foundation.dart';
import 'package:axichat/src/avatar/avatar_decode_safety.dart';
import 'package:axichat/src/calendar/models/calendar_availability_message.dart';
import 'package:axichat/src/calendar/interop/calendar_task_attachment_import_source.dart';
import 'package:axichat/src/calendar/models/calendar_fragment.dart';
import 'package:axichat/src/calendar/models/calendar_model.dart';
import 'package:axichat/src/calendar/models/calendar_alarm.dart';
import 'package:axichat/src/calendar/models/reminder_preferences.dart';
import 'package:axichat/src/calendar/reminders/reminder_service.dart';
import 'package:axichat/src/calendar/scheduling/meeting_attendance_service.dart';
import 'package:axichat/src/xmpp/pubsub/meeting_attendance_pubsub_manager.dart';
import 'package:axichat/src/calendar/models/calendar_sync_message.dart';
import 'package:axichat/src/calendar/bloc/calendar_state.dart';
import 'package:axichat/src/calendar/storage/calendar_state_storage_codec.dart';
import 'package:axichat/src/calendar/storage/storage_builders.dart';
import 'package:axichat/src/calendar/sync/calendar_sync_eligibility.dart';
import 'package:axichat/src/calendar/sync/calendar_sync_manager.dart';
import 'package:axichat/src/calendar/sync/calendar_sync_state.dart';
import 'package:axichat/src/calendar/sync/calendar_sync_dispatch.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:axichat/src/common/capability.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/app_owned_file_reference.dart';
import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/composer_attachment_staging.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/common/defer.dart';
import 'package:axichat/src/common/event_manager.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/file_metadata_tools.dart';
import 'package:axichat/src/common/foreground_notification_snapshot.dart';
import 'package:axichat/src/common/foreground_task_messages.dart';
import 'package:axichat/src/common/generate_random.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/history_import.dart';
import 'package:axichat/src/common/message_links.dart';
import 'package:axichat/src/common/anti_abuse_sync.dart' as anti_abuse;
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/common/network_availability.dart';
import 'package:axichat/src/common/network_safety.dart';
import 'package:axichat/src/common/safe_logging.dart';
import 'package:axichat/src/common/security_flags.dart';
import 'package:axichat/src/common/search/search_models.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/url_safety.dart';
import 'package:axichat/src/common/message_content_limits.dart';
import 'package:axichat/src/common/media_decode_safety.dart';
import 'package:axichat/src/common/draft_limits.dart';
import 'package:axichat/src/common/sync_rate_limiter.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/demo/demo_chats.dart';
import 'package:axichat/src/demo/demo_mode.dart';
import 'package:axichat/src/email/util/delta_jids.dart';
import 'package:axichat/src/email/util/email_message_ids.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/notifications/notification_service.dart';
import 'package:axichat/src/notifications/notification_payload.dart';
import 'package:axichat/src/storage/app_storage.dart';
import 'package:axichat/src/xmpp/muc/muc_join_state.dart';
import 'package:axichat/src/xmpp/muc/occupant.dart';
import 'package:axichat/src/xmpp/muc/room_state.dart';
import 'package:axichat/src/storage/database.dart' hide DraftAttachmentRef;
import 'package:axichat/src/storage/impatient_completer.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/storage/state_store.dart';
import 'package:axichat/src/xmpp/pubsub/bookmarks_manager.dart';
import 'package:axichat/src/xmpp/pubsub/calendar_snapshot_pubsub_manager.dart';
import 'package:axichat/src/xmpp/pubsub/chat_settings_pubsub_manager.dart';
import 'package:axichat/src/xmpp/pubsub/conversation_index_manager.dart';
import 'package:axichat/src/xmpp/pubsub/contacts_pubsub_manager.dart';
import 'package:axichat/src/xmpp/pubsub/drafts_pubsub_manager.dart';
import 'package:axichat/src/xmpp/pubsub/address_block_pubsub_manager.dart';
import 'package:axichat/src/xmpp/connection/foreground_socket.dart';
import 'package:axichat/src/xmpp/pubsub/mds_displayed_pubsub_manager.dart';
import 'package:axichat/src/xmpp/pubsub/message_collections_pubsub_manager.dart';
import 'package:axichat/src/xmpp/pubsub/recipient_folder_rules_pubsub_manager.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_error_extensions.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_events.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_forms.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_hub_manager.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_manager.dart';
import 'package:axichat/src/xmpp/pubsub/pubsub_support.dart';
import 'package:axichat/src/xmpp/pubsub/settings_pubsub_manager.dart';
import 'package:axichat/src/xmpp/pubsub/reminders_pubsub_manager.dart';
import 'package:axichat/src/xmpp/xmpp_operation_events.dart';
import 'package:axichat/src/xmpp/omemo/legacy_omemo.dart';
import 'package:crypto/crypto.dart' show sha1, sha256;
import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';
import 'package:moxlib/moxlib.dart' as moxlib;
import 'package:moxxmpp/moxxmpp.dart' as mox;
import 'package:moxxmpp/src/util/queue.dart' show StanzaQueueOverflowException;
// ignore: implementation_imports
import 'package:moxxmpp/src/xeps/xep_0198/types.dart' show StreamManagementData;
import 'package:moxxmpp_socket_tcp/moxxmpp_socket_tcp.dart' as mox_tcp;
import 'package:omemo_dart/omemo_dart.dart' as omemo show BTBVTrustState;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
// ignore: depend_on_referenced_packages
import 'package:pointycastle/export.dart' as pointycastle;
import 'package:retry/retry.dart' show RetryOptions;
import 'package:stream_transform/stream_transform.dart';
import 'package:uuid/uuid.dart';
import 'package:xml/xml_events.dart';

import 'package:axichat/src/calendar/sync/calendar_snapshot_codec.dart';

part 'stream/base_stream_service.dart';

part 'blocking/blocking_service.dart';

part 'pubsub/pubsub_service.dart';

part 'settings/settings_sync_service.dart';
part 'settings/reminder_sync_service.dart';
part 'settings/meeting_attendance_sync_service.dart';

part 'chats/chats_service.dart';

part 'contacts/contact_directory_storage.dart';

part 'avatar/avatar_service.dart';

part 'muc/muc_service.dart';

part 'muc/muc_join_bootstrap_manager.dart';

part 'message/message_service.dart';

part 'calendar/personal_calendar_pubsub_service.dart';

part 'demo/demo_script_service.dart';

part 'message/message_stanza_manager.dart';

part 'message/xhtml_im_manager.dart';

part 'omemo/legacy_omemo_service.dart';
part 'omemo/legacy_omemo_manager.dart';

part 'presence/presence_service.dart';

part 'roster/roster_service.dart';

part 'connection/xmpp_connection.dart';
part 'connection/xmpp_endpoint_resolver.dart';
part 'connection/outbound_xml_sanitizer_manager.dart';

sealed class XmppException implements Exception {
  XmppException([this.wrapped]) : super();

  final Object? wrapped;
}

final class XmppAuthenticationException extends XmppException {
  XmppAuthenticationException([super.wrapped]);
}

final class XmppNetworkException extends XmppException {
  XmppNetworkException([super.wrapped]);
}

final class XmppUserNotFoundException extends XmppException {
  XmppUserNotFoundException([super.wrapped]);
}

final class XmppAlreadyConnectedException extends XmppException {}

final class XmppDatabaseCreationException extends XmppException {
  XmppDatabaseCreationException([super.wrapped]);
}

final class XmppUnknownException extends XmppException {
  XmppUnknownException([super.wrapped]);
}

final class XmppAbortedException extends XmppException {}

final class XmppSyncIncompleteException extends XmppException {}

final class XmppMessageException extends XmppException {
  XmppMessageException([super.wrapped]);
}

final class XmppPinPermissionException extends XmppMessageException {}

final class XmppPinAlreadyPinnedException extends XmppMessageException {}

final class XmppMucCreateConflictException extends XmppMessageException {}

final class XmppForeignDomainException extends XmppMessageException {}

final class XmppRosterException extends XmppException {}

final class XmppContactDirectoryException extends XmppException {}

final class XmppPresenceException extends XmppException {}

final class XmppBlocklistException extends XmppException {}

final class XmppBlockSaveException extends XmppBlocklistException {}

final class XmppBlockUnsupportedException extends XmppException {}

final class XmppBlockUnconfirmedException extends XmppException {}

final class XmppBlockUnavailableException extends XmppException {}

final class XmppBlockDomainCoveredException extends XmppException {
  XmppBlockDomainCoveredException(this.domain);
  final String domain;
}

final class XmppSpamReportUnsupportedException extends XmppException {}

final class XmppSpamReportException extends XmppException {}

final class ForegroundServiceUnavailableException extends XmppException {
  ForegroundServiceUnavailableException([super.wrapped]);
}

final class XmppAvatarException extends XmppException {
  XmppAvatarException([super.wrapped]);
}

final class XmppDisconnectedException extends XmppException {}

final class XmppFileTooBigException extends XmppMessageException {
  XmppFileTooBigException(this.maxBytes);

  final int? maxBytes;
}

final class XmppUploadUnavailableException extends XmppMessageException {}

final class XmppUploadNotSupportedException extends XmppMessageException {}

final class XmppUploadMisconfiguredException extends XmppMessageException {
  XmppUploadMisconfiguredException([this.diagnostics]);

  final String? diagnostics;
}

enum XmppPingExpectation {
  none,
  responseExpected;

  bool get expectsResponse => this == XmppPingExpectation.responseExpected;
}

final class XmppKeepAliveManager extends mox.XmppManagerBase {
  XmppKeepAliveManager() : super(managerId);

  static const String managerId = 'axi.keepalive';

  @override
  Future<bool> isSupported() async => true;

  XmppPingExpectation sendPing() {
    final attrs = getAttributes();
    final socket = attrs.getSocket();

    if (socket.managesKeepalives()) {
      logger.finest('Not sending ping as the socket manages it.');
      return XmppPingExpectation.none;
    }

    final stream = attrs.getManagerById<mox.StreamManagementManager>(
      mox.smManager,
    );
    if (stream != null && stream.isStreamManagementEnabled()) {
      logger.finest('Sending an ack ping as Stream Management is enabled');
      stream.sendAckRequestPing();
      return XmppPingExpectation.responseExpected;
    }

    if (socket.whitespacePingAllowed()) {
      logger.finest(
        'Sending a whitespace ping as Stream Management is not enabled',
      );
      attrs.getConnection().sendWhitespacePing();
      return XmppPingExpectation.none;
    }

    logger.warning(
      'Cannot send keepalives as SM is not available, the socket disallows whitespace pings and does not manage its own keepalives. Cannot guarantee that the connection survives.',
    );
    return XmppPingExpectation.none;
  }
}

final class XmppPingController {
  XmppPingController({
    required XmppConnection Function() connection,
    required bool Function() isConnected,
    required Future<void> Function() onConnectionFailure,
    required Logger logger,
    required String operationNamePrefix,
  }) : _connection = connection,
       _isConnected = isConnected,
       _onConnectionFailure = onConnectionFailure,
       _log = logger,
       _operationNamePrefix = operationNamePrefix;

  static const Duration _idlePingInterval = Duration(minutes: 2);
  static const Duration _minIdleDelay = Duration(seconds: 10);
  static const Duration _pingTimeout = Duration(seconds: 20);

  final XmppConnection Function() _connection;
  final bool Function() _isConnected;
  final Future<void> Function() _onConnectionFailure;
  final Logger _log;
  final String _operationNamePrefix;

  Timer? _idleTimer;
  Timer? _pingTimeoutTimer;
  DateTime? _lastPingSentAt;

  void setConnected(bool connected) {
    if (connected) {
      _scheduleIdleCheck();
      return;
    }
    stop();
  }

  void stop() {
    _idleTimer?.cancel();
    _idleTimer = null;
    _pingTimeoutTimer?.cancel();
    _pingTimeoutTimer = null;
    _lastPingSentAt = null;
  }

  XmppTrafficTracker _trafficTracker() => _connection().socketWrapper;

  void _scheduleIdleCheck() {
    _idleTimer?.cancel();
    if (!_isConnected()) {
      return;
    }
    final delay = _nextIdleDelay();
    if (delay == Duration.zero) {
      _handleIdleCheck();
      return;
    }
    _idleTimer = Timer(delay, _handleIdleCheck);
  }

  Duration _nextIdleDelay() {
    final now = DateTime.timestamp();
    final tracker = _trafficTracker();
    final lastTraffic = _latestTraffic(
      tracker.lastIncomingAt,
      tracker.lastOutgoingAt,
      _lastPingSentAt,
    );
    if (lastTraffic == null) {
      return _idlePingInterval;
    }
    final elapsed = now.difference(lastTraffic);
    final remaining = _idlePingInterval - elapsed;
    if (remaining <= Duration.zero) {
      return Duration.zero;
    }
    if (remaining < _minIdleDelay) {
      return _minIdleDelay;
    }
    return remaining;
  }

  DateTime? _latestTraffic(
    DateTime? incoming,
    DateTime? outgoing,
    DateTime? pingSentAt,
  ) {
    if (incoming == null) {
      if (outgoing == null) {
        return pingSentAt;
      }
      if (pingSentAt == null) {
        return outgoing;
      }
      return outgoing.isAfter(pingSentAt) ? outgoing : pingSentAt;
    }
    if (outgoing == null) {
      if (pingSentAt == null) {
        return incoming;
      }
      return incoming.isAfter(pingSentAt) ? incoming : pingSentAt;
    }
    final candidate = incoming.isAfter(outgoing) ? incoming : outgoing;
    if (pingSentAt == null) {
      return candidate;
    }
    return candidate.isAfter(pingSentAt) ? candidate : pingSentAt;
  }

  void _handleIdleCheck() {
    _idleTimer = null;
    if (!_isConnected()) {
      return;
    }
    final now = DateTime.timestamp();
    final tracker = _trafficTracker();
    final lastTraffic = _latestTraffic(
      tracker.lastIncomingAt,
      tracker.lastOutgoingAt,
      _lastPingSentAt,
    );
    if (lastTraffic != null &&
        now.difference(lastTraffic) < _idlePingInterval) {
      _scheduleIdleCheck();
      return;
    }
    fireAndForget(_sendPing, operationName: '$_operationNamePrefix.idlePing');
  }

  Future<void> _sendPing() async {
    final connection = _connection();
    final connectionState = await connection.getConnectionState();
    if (connectionState != mox.XmppConnectionState.connected) {
      _log.fine('Skipping idle ping because the XMPP stream is not connected.');
      stop();
      await _onConnectionFailure();
      return;
    }

    final manager = connection.getManager<XmppKeepAliveManager>();
    if (manager == null) {
      _scheduleIdleCheck();
      return;
    }
    final expectation = manager.sendPing();
    _lastPingSentAt = DateTime.timestamp();
    if (expectation.expectsResponse) {
      _schedulePingTimeout();
    } else {
      _pingTimeoutTimer?.cancel();
      _pingTimeoutTimer = null;
    }
    _scheduleIdleCheck();
  }

  void _schedulePingTimeout() {
    _pingTimeoutTimer?.cancel();
    final sentAt = _lastPingSentAt;
    if (sentAt == null) {
      return;
    }
    _pingTimeoutTimer = Timer(_pingTimeout, () {
      _pingTimeoutTimer = null;
      if (!_isConnected()) {
        return;
      }
      final tracker = _trafficTracker();
      final lastIncoming = tracker.lastIncomingAt;
      if (lastIncoming != null && lastIncoming.isAfter(sentAt)) {
        return;
      }
      fireAndForget(
        _onConnectionFailure,
        operationName: '$_operationNamePrefix.pingTimeoutReconnect',
      );
    });
  }
}

typedef ConnectionState = mox.XmppConnectionState;

enum XmppForegroundSocketState { uninitialized, direct, foreground }

abstract interface class XmppBase {
  XmppBase();

  late XmppConnection _connection;
  bool _hasInitializedConnection = false;

  void _setConnection(XmppConnection connection) {
    _connection = connection;
    _hasInitializedConnection = true;
  }

  XmppBase get owner;

  String? get myJid;

  String? get resource;

  String? get username;

  AppLocalizations get localizations;

  mox.JID? get _myJid;

  PubSubSupport get pubSubSupport;

  Stream<PubSubSupport> get pubSubSupportStream;

  bool get autoDownloadImages;

  bool get autoDownloadVideos;

  bool get autoDownloadDocuments;

  bool get autoDownloadArchives;

  void updateAttachmentAutoDownloadSettings({
    required bool imagesEnabled,
    required bool videosEnabled,
    required bool documentsEnabled,
    required bool archivesEnabled,
  });

  Stream<
    ({
      String accountJid,
      Map<String, dynamic> current,
      Map<String, dynamic> pendingPatch,
    })
  >
  get settingsSyncUpdateStream;

  Future<void> seedSettingsSyncSnapshot(
    Map<String, dynamic> settings, {
    required Map<String, dynamic> pendingPatch,
  });

  Future<bool> applySettingsSyncPatch(Map<String, dynamic> patch) =>
      applySettingsSyncPatchAndWait(patch);

  Future<bool> applySettingsSyncPatchAndWait(Map<String, dynamic> patch);

  Future<bool> _archiveMediaSettingsReady(int epoch);

  Future<Chat?> applyStoredChatSettings(Chat? chat);

  Future<void> acceptMessageRequest(
    String chatId, {
    required int operationEpoch,
  });

  Future<List<Chat>> applyStoredChatSettingsToList(List<Chat> chats);

  Stream<PersonalCalendarSnapshotSyncSignal> get personalCalendarSnapshotStream;

  Future<CalendarSnapshotPublishStatus> publishPersonalCalendarSnapshot({
    required PersonalCalendarModelReader readModel,
    required PersonalCalendarModelApplier applyModel,
    required CalendarSnapshotSyncOrigin origin,
    PersonalCalendarSnapshotStatusHandler? onSnapshotPublishStatusChanged,
  });

  Future<CalendarSnapshotPublishStatus> syncPersonalCalendarSnapshot({
    required PersonalCalendarModelReader readModel,
    required PersonalCalendarModelApplier applyModel,
    required CalendarSnapshotSyncOrigin origin,
    bool publishIfChanged = false,
    PersonalCalendarSnapshotStatusHandler? onSnapshotPublishStatusChanged,
  });

  Future<CalendarSnapshotPublishStatus> bootstrapPersonalCalendarSnapshot({
    required PersonalCalendarModelReader readModel,
    required PersonalCalendarModelApplier applyModel,
    PersonalCalendarSnapshotStatusHandler? onSnapshotPublishStatusChanged,
  });

  bool allowsAutoDownloadMetadata(FileMetadataData metadata);

  void scheduleForegroundNotificationSnapshotPublish() {}

  Future<bool> ensureForegroundNotificationSnapshotReady() async => false;

  Future<PubSubSupport> refreshPubSubSupport({bool force = false});

  CapabilityDecision decidePubSubSupport({
    required bool supported,
    required String featureLabel,
  });

  ConversationIndexManager? get conversationIndexManager;

  Future<void> _seedConversationIndexForDirectChatCreation(String jid);

  Future<CapabilityDecision> decideFeatureSupport({
    required String jid,
    required String feature,
    required String featureLabel,
  });

  RegisteredStateKey get selfAvatarPathKey;

  RegisteredStateKey get selfAvatarHashKey;

  RegisteredStateKey get selfAvatarPendingPublishKey;

  SecretKey? get avatarEncryptionKey;

  Avatar? get cachedSelfAvatar;

  Stream<Avatar?> get selfAvatarStream;

  bool get selfAvatarHydrating;

  Stream<bool> get selfAvatarHydratingStream;

  List<int> secureBytes(int length);

  Future<XmppDatabase> get database;

  String? get activeDatabasePrefix => null;

  Future<Avatar?> getOwnAvatar();

  Stream<void> get databaseReloadStream;

  int get lifecycleEpoch;

  bool get needsReset => false;

  EventManager<mox.XmppEvent>? _eventManagerInstance;

  EventManager<mox.XmppEvent> get _eventManager =>
      _eventManagerInstance ??= _buildEventManager();

  EventManager<mox.XmppEvent> _buildEventManager() {
    final manager = EventManager<mox.XmppEvent>();
    resetBootstrapOperations();
    configureEventHandlers(manager);
    return manager;
  }

  void configureEventHandlers(EventManager<mox.XmppEvent> manager) {}

  void resetBootstrapOperations() {}

  void registerBootstrapOperation(XmppBootstrapOperation operation) {}

  Future<void> runBootstrapOperations(XmppBootstrapTrigger trigger) async {}

  int get _bootstrapOperationEpoch => 0;

  bool _bootstrapRunAborted(int runEpoch) => false;

  Future<void>? get _activeMamBootstrapOperation => null;

  XmppForegroundSocketState get foregroundSocketState =>
      XmppForegroundSocketState.uninitialized;

  bool get usingForegroundSocket => false;

  void resetEventHandlers() {
    _eventManagerInstance?.unregisterAllHandlers();
    _eventManagerInstance = null;
    resetBootstrapOperations();
  }

  List<String> get discoFeatures => const <String>[];

  List<mox.XmppManagerBase> get featureManagers => [];

  List<mox.XmppManagerBase> get pubSubFeatureManagers =>
      const <mox.XmppManagerBase>[];

  ConnectionState get connectionState;

  Stream<ConnectionState> get connectivityStream;

  bool get protocolActionsReady;

  Future<String?> connect({
    required String jid,
    required String password,
    required String databasePrefix,
    required String databasePassphrase,
    bool preHashed = false,
    bool reuseExistingSession = false,
    bool forceFreshAuthentication = false,
  });

  Future<void> authenticateCurrentSession(
    String principalJid, {
    required Duration timeout,
    required Future<void> cancelled,
  });

  Future<void> resumeOfflineSession({
    required String jid,
    required String databasePrefix,
    required String databasePassphrase,
    String? password,
    bool preHashed = false,
    void Function()? checkCurrent,
  });

  Future<void> disconnect();

  Future<void> pauseAutomaticReconnect();

  Future<void> cleanupUnregisterLocalData({
    required String jid,
    String? databasePrefix,
  });

  Future<V> _dbOpReturning<D extends Database, V>(
    FutureOr<V> Function(D) operation,
  );

  LinkedXmppBlockingManager? linkedBlockingManager(String accountJid);

  String _principalXmppAccountJidForAction() {
    final principalJid = myJid;
    final parsedPrincipalJid = parseJid(principalJid);
    if (principalJid == null ||
        parsedPrincipalJid == null ||
        parsedPrincipalJid.local.isEmpty ||
        !parsedPrincipalJid.isBare() ||
        normalizedBareAddressValue(principalJid) != principalJid) {
      throw StateError('Principal XMPP chat identity is unavailable.');
    }
    return principalJid;
  }

  Chat? _principalXmppActionTargetForStoredChat(Chat chat) {
    final principalJid = _principalXmppAccountJidForAction();
    final storedChatId = chat.chatId.trim();
    if (storedChatId.isEmpty ||
        chat.chatId != storedChatId ||
        chat.defaultTransport != MessageTransport.xmpp ||
        chat.type == ChatType.note) {
      throw StateError('Chat $storedChatId is not an XMPP conversation.');
    }
    final accountJid = chat.accountJid;
    final peerJid = chat.peerJid;
    final parsedAccountJid = parseJid(accountJid);
    final parsedPeerJid = parseJid(peerJid);
    if (accountJid == null ||
        peerJid == null ||
        parsedAccountJid == null ||
        parsedPeerJid == null ||
        parsedAccountJid.local.isEmpty ||
        !parsedAccountJid.isBare() ||
        !parsedPeerJid.isBare() ||
        normalizedBareAddressValue(accountJid) != accountJid ||
        normalizedBareAddressValue(peerJid) != peerJid) {
      throw StateError('Chat $storedChatId has inconsistent XMPP identity.');
    }
    return accountJid == principalJid ? chat : null;
  }

  Future<Chat?> _principalXmppChatForAction(String chatId) async {
    final storedChatId = chatId.trim();
    if (storedChatId.isEmpty) {
      throw StateError(
        'Cannot resolve an XMPP action without a chat identity.',
      );
    }
    final chat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) => db.getChat(storedChatId),
    );
    if (chat == null || chat.chatId != storedChatId) {
      throw StateError('Chat $storedChatId is not an XMPP conversation.');
    }
    return _principalXmppActionTargetForStoredChat(chat);
  }

  bool isPrincipalXmppChatActionTarget(Chat chat) =>
      _principalXmppActionTargetForStoredChat(chat) != null;

  Future<void> _dbOp<T extends Database>(
    FutureOr<void> Function(T) operation, {
    bool awaitDatabase = false,
  });

  Future<void> _reset() async {}

  bool get isDatabaseReady;

  bool get isStateStoreReady;

  Stream<XmppOperationEvent> get xmppOperationStream;

  Future<void> retryEncryptionPublication(String accountJid);

  void emitXmppOperation(XmppOperationEvent event) {}

  Stream<XmppMailPushHint> get mailPushHintStream;

  void emitMailPushHint(XmppMailPushHint hint) {}

  void emitOmemoActivity(
    mox.OmemoActivityEvent event, {
    required String accountJid,
  }) {}

  bool get demoOfflineMode;
}

class _AxiEntityCapabilitiesManager extends mox.EntityCapabilitiesManager {
  _AxiEntityCapabilitiesManager(
    super.capabilityHashBase, {
    required bool Function(mox.JID jid) shouldIgnoreJid,
  }) : _shouldIgnoreJid = shouldIgnoreJid;

  final bool Function(mox.JID jid) _shouldIgnoreJid;

  @override
  // ignore: invalid_use_of_visible_for_testing_member
  Future<mox.StanzaHandlerData> onPresence(
    mox.Stanza stanza,
    mox.StanzaHandlerData state,
  ) async {
    final from = stanza.from;
    if (from != null) {
      try {
        final jid = mox.JID.fromString(from);
        if (_shouldIgnoreJid(jid)) {
          return state;
        }
      } on Exception {
        // Fall through and let the base manager handle malformed JIDs.
      }
    }
    // ignore: invalid_use_of_visible_for_testing_member
    return super.onPresence(stanza, state);
  }
}

enum XmppBootstrapTrigger { fullNegotiation, resumedNegotiation, manualRefresh }

final class XmppBootstrapOperation {
  const XmppBootstrapOperation({
    required this.key,
    required this.priority,
    required this.triggers,
    required this.operationName,
    required this.run,
    this.lane,
    this.startAfter = const [],
    this.finishAfterManualRefresh = false,
  });

  final Object key;
  final int priority;
  final Set<XmppBootstrapTrigger> triggers;
  final String operationName;
  final Future<void> Function() run;
  final Object? lane;
  final List<Object> startAfter;
  final bool finishAfterManualRefresh;
}

final class XmppMailPushHint {
  const XmppMailPushHint({required this.fromJid, this.toJid, this.stanzaId});

  final String fromJid;
  final String? toJid;
  final String? stanzaId;
}

enum _XmppBootstrapOperationOutcome { success, failed, aborted, skipped }

final class _ActiveBootstrapOperation {
  const _ActiveBootstrapOperation(this.future, this.activity, this.fallback);

  final Future<void> future;
  final XmppBootstrapActivity activity;
  final XmppPubSubOperation? fallback;
}

final class _XmppBootstrapRunResult {
  const _XmppBootstrapRunResult({
    required this.aborted,
    required this.failedOperationCount,
  });

  final bool aborted;
  final int failedOperationCount;

  bool get hasPartialWork => aborted || failedOperationCount > 0;
}

class XmppService extends XmppBase
    with
        BaseStreamService,
        AvatarService,
        PubSubService,
        SettingsSyncService,
        ReminderSyncService,
        MeetingAttendanceSyncService,
        BlockingService,
        MessageService,
        PersonalCalendarPubSubService,
        MucService,
        ChatsService,
        DemoScriptService,
        OmemoService,
        RosterService,
        ContactDirectoryStorage,
        PresenceService {
  XmppService._(
    this._connectionFactory,
    this._stateStoreFactory,
    this._databaseFactory,
    this._notificationService,
    this._capability,
    this._connectingWatchdogTimeout,
    this._lifecycleStateProvider,
  ) {
    _pingController = XmppPingController(
      connection: () => _connection,
      isConnected: () => connectionState == ConnectionState.connected,
      onConnectionFailure: () async {
        _setConnectionState(ConnectionState.notConnected);
        await requestReconnect(ReconnectTrigger.autoFailure);
      },
      logger: _xmppLogger,
      operationNamePrefix: 'XmppService',
    );
    _foregroundNotificationShownSubscription = foregroundNotificationShownStream
        .listen(_rememberForegroundNotificationDedupeKeys);
  }

  static XmppService? _instance;

  @visibleForTesting
  factory XmppService.forTesting({
    bool mamNegotiated = false,
    required XmppConnection connection,
    required XmppDatabase database,
    required XmppStateStore stateStore,
    required NotificationService notificationService,
  }) {
    final service = XmppService._(
      () => connection,
      (_, _) => stateStore,
      (_, _, _) => database,
      notificationService,
      const Capability(),
      _defaultConnectingWatchdogTimeout,
      () => AppLifecycleState.resumed,
    ).._setConnection(connection);
    service._myJid = connection.connectionSettings.jid;
    service._database.complete(database);
    service._stateStore.complete(stateStore);
    service._synchronousConnection.complete();
    service._streamNegotiationsDone.complete();
    service._hasMamNegotiatedStream = mamNegotiated;
    service._connectionState = ConnectionState.connected;
    service._syncedEditsReady.value = true;
    return service;
  }

  static const bool _enableStreamManagement = true;
  static const String entityCapabilitiesNode = 'https://axichat.im/caps';
  static const NotificationPayloadCodec _notificationPayloadCodec =
      NotificationPayloadCodec();
  static const _defaultConnectingWatchdogTimeout = Duration(seconds: 20);
  static const _foregroundNotificationSnapshotAckTimeout = Duration(seconds: 5);
  final Map<String, String> _notificationPayloadCache = <String, String>{};
  final Map<String, String> _notificationPayloadLowerCache = <String, String>{};
  bool _notificationPayloadCacheReady = false;
  Future<void>? _notificationPayloadCacheFuture;
  int _foregroundNotificationSnapshotSequence = 0;
  static const int _notificationPayloadLookupStart = 0;
  static const int _notificationPayloadLookupEnd = 0;
  static const Duration _foregroundNotificationDedupeTtl = Duration(
    seconds: 90,
  );

  factory XmppService({
    required FutureOr<XmppConnection> Function() buildConnection,
    required FutureOr<XmppStateStore> Function(String, String) buildStateStore,
    required FutureOr<XmppDatabase> Function(String, String, String)
    buildDatabase,
    NotificationService? notificationService,
    Capability capability = const Capability(),
    Duration connectingWatchdogTimeout = _defaultConnectingWatchdogTimeout,
    AppLifecycleState? Function()? lifecycleStateProvider,
  }) => _instance ??= XmppService._(
    buildConnection,
    buildStateStore,
    buildDatabase,
    notificationService ?? NotificationService(),
    capability,
    connectingWatchdogTimeout,
    lifecycleStateProvider ?? () => SchedulerBinding.instance.lifecycleState,
  );

  final Logger _xmppLogger = Logger('XmppService');
  final AppLifecycleState? Function() _lifecycleStateProvider;
  var _stateStore = ImpatientCompleter(Completer<XmppStateStore>());
  var _database = ImpatientCompleter(Completer<XmppDatabase>());
  StreamController<void> _databaseReloadController =
      StreamController<void>.broadcast(sync: true);
  StreamController<String> _authenticationFailureController =
      StreamController<String>.broadcast();
  var _lifecycleEpoch = 0;
  var _activeDbOperations = 0;
  Completer<void>? _dbOperationsDrained;
  @override
  String? _databasePrefix;

  @override
  String? get activeDatabasePrefix {
    final prefix = _databasePrefix?.trim();
    if (prefix == null || prefix.isEmpty) {
      return null;
    }
    return prefix;
  }

  final FutureOr<XmppConnection> Function() _connectionFactory;
  final FutureOr<XmppStateStore> Function(String, String) _stateStoreFactory;
  final FutureOr<XmppDatabase> Function(String, String, String)
  _databaseFactory;
  final NotificationService _notificationService;
  final Capability _capability;
  final Duration _connectingWatchdogTimeout;
  AppLocalizations? _localizations;
  var _autoDownloadImages = false;
  var _autoDownloadVideos = false;
  var _autoDownloadDocuments = false;
  var _autoDownloadArchives = false;
  var _foregroundBackgroundMessageNotificationsEnabled = false;
  var _foregroundChatNotificationsMuted = false;
  var _foregroundEmailNotificationsMuted = false;
  var _foregroundNotificationPreviewsEnabled = false;
  ForegroundNotificationStrings _foregroundNotificationStrings =
      const ForegroundNotificationStrings.empty();
  final Map<String, DateTime> _foregroundNotificationDedupeKeys =
      <String, DateTime>{};

  @override
  AppLocalizations get localizations =>
      _localizations ?? lookupAppLocalizations(const ui.Locale('en'));

  void updateLocalizations(AppLocalizations localizations) {
    _localizations = localizations;
  }

  void updateForegroundNotificationStrings(
    ForegroundNotificationStrings strings,
  ) {
    if (_foregroundNotificationStrings == strings) {
      return;
    }
    _foregroundNotificationStrings = strings;
    scheduleForegroundNotificationSnapshotPublish();
  }

  void updateForegroundNotificationSettings({
    required bool backgroundMessageNotificationsEnabled,
    required bool chatNotificationsMuted,
    required bool emailNotificationsMuted,
    required bool notificationPreviewsEnabled,
  }) {
    if (_foregroundBackgroundMessageNotificationsEnabled ==
            backgroundMessageNotificationsEnabled &&
        _foregroundChatNotificationsMuted == chatNotificationsMuted &&
        _foregroundEmailNotificationsMuted == emailNotificationsMuted &&
        _foregroundNotificationPreviewsEnabled == notificationPreviewsEnabled) {
      return;
    }
    _foregroundBackgroundMessageNotificationsEnabled =
        backgroundMessageNotificationsEnabled;
    _foregroundChatNotificationsMuted = chatNotificationsMuted;
    _foregroundEmailNotificationsMuted = emailNotificationsMuted;
    _foregroundNotificationPreviewsEnabled = notificationPreviewsEnabled;
    scheduleForegroundNotificationSnapshotPublish();
  }

  bool get mamSupported => _mamSupportResolved && _mamSupported;

  String? get saltedPassword =>
      _hasInitializedConnection ? _connection.saltedPassword : null;

  Stream<bool> get mamSupportStream => _mamSupportController.stream;

  @override
  bool get autoDownloadImages => _autoDownloadImages;

  @override
  bool get autoDownloadVideos => _autoDownloadVideos;

  @override
  bool get autoDownloadDocuments => _autoDownloadDocuments;

  @override
  bool get autoDownloadArchives => _autoDownloadArchives;

  @override
  void updateAttachmentAutoDownloadSettings({
    required bool imagesEnabled,
    required bool videosEnabled,
    required bool documentsEnabled,
    required bool archivesEnabled,
  }) {
    _autoDownloadImages = imagesEnabled;
    _autoDownloadVideos = videosEnabled;
    _autoDownloadDocuments = documentsEnabled;
    _autoDownloadArchives = archivesEnabled;
  }

  @override
  bool allowsAutoDownloadMetadata(FileMetadataData metadata) {
    return switch (metadata.downloadCategory) {
      FileMetadataDownloadCategory.image => _autoDownloadImages,
      FileMetadataDownloadCategory.video => _autoDownloadVideos,
      FileMetadataDownloadCategory.document => _autoDownloadDocuments,
      FileMetadataDownloadCategory.archive => _autoDownloadArchives,
    };
  }

  @override
  void scheduleForegroundNotificationSnapshotPublish() {
    fireAndForget(
      () => _publishForegroundNotificationSnapshot(source: 'scheduled'),
      operationName: 'XmppService.publishForegroundNotificationSnapshot',
    );
  }

  @override
  Future<bool> ensureForegroundNotificationSnapshotReady() {
    return _publishForegroundNotificationSnapshot(source: 'activation');
  }

  Future<bool> _publishForegroundNotificationSnapshot({
    required String source,
  }) async {
    if (!Platform.isAndroid) {
      _xmppLogger.fine(
        'Skipping foreground notification snapshot publish: '
        'source=$source reason=notAndroid',
      );
      return false;
    }
    if (!_foregroundNotificationStrings.hasMessageLabels &&
        !_foregroundNotificationStrings.hasEmailLabels) {
      _xmppLogger.fine(
        'Skipping foreground notification snapshot publish: '
        'source=$source reason=missingLabels',
      );
      return false;
    }
    if (!_database.isCompleted) {
      _xmppLogger.fine(
        'Skipping foreground notification snapshot publish: '
        'source=$source reason=databaseNotReady',
      );
      return false;
    }
    final accountJid = normalizedBareAddressValue(myJid);
    if (accountJid == null) {
      _xmppLogger.fine(
        'Skipping foreground notification snapshot publish: '
        'source=$source reason=missingJid',
      );
      return false;
    }
    try {
      if (!await foregroundTaskBridge.isRunning()) {
        _xmppLogger.fine(
          'Skipping foreground notification snapshot publish: '
          'source=$source reason=foregroundTaskStopped',
        );
        return false;
      }
      final snapshotData =
          await _dbOpReturning<
            XmppDatabase,
            ({
              List<Chat> chats,
              List<BlocklistData> blocklist,
              List<EmailBlocklistEntry> emailBlocks,
            })
          >(
            (db) async => (
              chats: await db.getChats(start: 0, end: 0),
              blocklist: await db.getBlocklist(start: 0, end: 0),
              emailBlocks: await db.getEmailBlocklist(),
            ),
          );
      final chats = await applyStoredChatSettingsToList(snapshotData.chats);
      final snapshot = ForegroundNotificationSnapshot(
        accountJid: accountJid,
        backgroundMessageNotificationsEnabled:
            _foregroundBackgroundMessageNotificationsEnabled,
        chatNotificationsMuted: _foregroundChatNotificationsMuted,
        emailNotificationsMuted: _foregroundEmailNotificationsMuted,
        notificationPreviewsEnabled: _foregroundNotificationPreviewsEnabled,
        strings: _foregroundNotificationStrings,
        chatPolicies: _foregroundNotificationPoliciesFor(chats),
        blockedJids: snapshotData.blocklist.map((entry) => entry.jid),
        emailBlockRuleIds: snapshotData.emailBlocks.map(
          (entry) => entry.ruleId,
        ),
      );
      final token = (++_foregroundNotificationSnapshotSequence).toString();
      final ack = Completer<bool>();
      final listenerId = '$foregroundNotificationSnapshotPrefix:$token';
      Future<void> handleAck(String data) async {
        if (!data.startsWith(
          '$foregroundNotificationSnapshotAckPrefix$foregroundTaskMessageSeparator',
        )) {
          return;
        }
        final payload = data.substring(
          '$foregroundNotificationSnapshotAckPrefix$foregroundTaskMessageSeparator'
              .length,
        );
        if (payload == token && !ack.isCompleted) {
          ack.complete(true);
        }
      }

      foregroundTaskBridge.registerListener(listenerId, handleAck);
      final bool acknowledged;
      try {
        await foregroundTaskBridge.send([
          foregroundNotificationSnapshotPrefix,
          token,
          snapshot.encode(),
        ]);
        acknowledged = await ack.future.timeout(
          _foregroundNotificationSnapshotAckTimeout,
          onTimeout: () => false,
        );
      } finally {
        foregroundTaskBridge.unregisterListener(listenerId);
      }
      if (!acknowledged) {
        _xmppLogger.fine(
          'Foreground notification snapshot was not acknowledged: '
          'source=$source',
        );
        return false;
      }
      _xmppLogger.fine(
        'Published foreground notification snapshot: source=$source',
      );
      return true;
    } on MissingPluginException catch (error, stackTrace) {
      _xmppLogger.fine(
        'Foreground task plugin unavailable while publishing notification snapshot.',
        error,
        stackTrace,
      );
      return false;
    } on XmppAbortedException {
      return false;
    }
  }

  Iterable<ForegroundChatNotificationPolicy> _foregroundNotificationPoliciesFor(
    Iterable<Chat> chats,
  ) sync* {
    for (final chat in chats) {
      if (chat.archived || chat.isDetachedArchive || chat.accountJid == null) {
        continue;
      }
      final addressKeys = <String>{?normalizedAddressKey(chat.peerJid)};
      if (addressKeys.isEmpty) {
        continue;
      }
      yield ForegroundChatNotificationPolicy(
        accountJid: chat.accountJid,
        suppressed: chat.spam,
        addressKeys: addressKeys,
        title: chat.localizedDisplayName(localizations),
        threadKey: _notificationPayloadCodec.encodeChatId(chat.chatId) ?? '',
        isGroupConversation: chat.type == ChatType.groupChat,
        myNickname: chat.myNickname,
        previewSetting: switch (chat.notificationPreviewSetting) {
          NotificationPreviewSetting.show =>
            ForegroundNotificationPreviewSetting.show,
          NotificationPreviewSetting.hide =>
            ForegroundNotificationPreviewSetting.hide,
          null => null,
        },
        notificationBehavior: switch (chat.effectiveNotificationBehavior) {
          ChatNotificationBehavior.muted =>
            ForegroundChatNotificationBehavior.muted,
          ChatNotificationBehavior.alwaysNotify =>
            ForegroundChatNotificationBehavior.alwaysNotify,
          null => null,
        },
      );
    }
  }

  void _rememberForegroundNotificationDedupeKeys(List<String> keys) {
    final now = DateTime.timestamp();
    _foregroundNotificationDedupeKeys.removeWhere(
      (key, createdAt) =>
          now.difference(createdAt) > _foregroundNotificationDedupeTtl,
    );
    for (final key in keys) {
      final normalized = key.trim();
      if (normalized.isNotEmpty) {
        _foregroundNotificationDedupeKeys[normalized] = now;
      }
    }
  }

  bool _consumeForegroundNotificationForMessage(Message message) {
    final now = DateTime.timestamp();
    _foregroundNotificationDedupeKeys.removeWhere(
      (key, createdAt) =>
          now.difference(createdAt) > _foregroundNotificationDedupeTtl,
    );
    var consumed = false;
    for (final key in _foregroundNotificationDedupeKeysFor(message)) {
      if (_foregroundNotificationDedupeKeys.remove(key) != null) {
        consumed = true;
      }
    }
    return consumed;
  }

  Iterable<String> _foregroundNotificationDedupeKeysFor(Message message) sync* {
    for (final id in message.referenceIds) {
      if (foregroundNotificationStanzaDedupeKey(id) case final key?) {
        yield key;
      }
    }
  }

  @override
  Stream<void> get databaseReloadStream => _databaseReloadController.stream;

  Stream<String> get authenticationFailureStream =>
      _authenticationFailureController.stream;

  void _notifyDatabaseReloaded() {
    if (_databaseReloadController.isClosed) return;
    _databaseReloadController.add(null);
  }

  final fastTokenStorageKey = XmppStateStore.registerKey('fast_token');
  final userAgentStorageKey = XmppStateStore.registerKey('user_agent');
  final resourceStorageKey = XmppStateStore.registerKey('resource');

  StreamController<XmppOperationEvent> _xmppOperationController =
      StreamController<XmppOperationEvent>.broadcast();
  StreamController<XmppMailPushHint> _mailPushHintController =
      StreamController<XmppMailPushHint>.broadcast(sync: true);
  StreamSubscription<mox.OmemoActivityEvent>? _omemoActivitySubscription;
  late final StreamSubscription<List<String>>
  _foregroundNotificationShownSubscription;
  StreamSubscription<NetworkAvailability>? _networkAvailabilitySubscription;
  late final XmppPingController _pingController;

  @override
  XmppService get owner => this;

  @override
  Future<XmppDatabase> get database => _database.future;

  @override
  bool get isDatabaseReady => _database.isCompleted;

  @override
  bool get isStateStoreReady => _stateStore.isCompleted;

  @override
  int get lifecycleEpoch => _lifecycleEpoch;

  @override
  Stream<XmppOperationEvent> get xmppOperationStream =>
      _xmppOperationController.stream;

  @override
  void emitXmppOperation(XmppOperationEvent event) {
    if (_xmppOperationController.isClosed) return;
    if (kEnableDemoChats &&
        demoOfflineMode &&
        !_shouldAllowOperationEvent(event)) {
      return;
    }
    _handleDemoXmppOperationEvent(event);
    if (SafeLogging.refreshDiagnosticsEnabled &&
        (event.operationToken is XmppPubSubOperation || !event.isSuccess)) {
      SafeLogging.traceRefresh(
        'overlay kind=${event.kind.name} stage=${event.stage.name} success=${event.isSuccess} token=${identityHashCode(event.operationToken)}',
      );
    }
    _xmppOperationController.add(event);
  }

  @override
  Stream<XmppMailPushHint> get mailPushHintStream =>
      _mailPushHintController.stream;

  @override
  void emitMailPushHint(XmppMailPushHint hint) {
    if (_mailPushHintController.isClosed) return;
    _mailPushHintController.add(hint);
  }

  @override
  bool get demoOfflineMode => _demoOfflineMode;

  @override
  void emitOmemoActivity(
    mox.OmemoActivityEvent event, {
    required String accountJid,
  }) {
    final operationEvent = event.toXmppOperationEvent(accountJid: accountJid);
    if (operationEvent != null) {
      emitXmppOperation(operationEvent);
    }
  }

  @override
  String? get myJid => normalizedBareAddressValue(_myJid?.toBare().toString());

  @override
  mox.JID? _myJid;

  Future<String?> resolveNotificationPayload(String payload) async {
    final trimmed = payload.trim();
    if (trimmed.isEmpty ||
        !_notificationPayloadCodec.isPayloadLengthValid(trimmed)) {
      return null;
    }
    if (_notificationPayloadCacheReady) {
      final cached = _resolveCachedNotificationPayload(trimmed);
      if (cached != null) {
        if (await _chatExists(cached)) {
          return cached;
        }
        _invalidateNotificationPayloadCache();
      }
    }
    await _refreshNotificationPayloadCache();
    final resolved = _resolveCachedNotificationPayload(trimmed);
    if (resolved == null) {
      return null;
    }
    if (await _chatExists(resolved)) {
      return resolved;
    }
    _invalidateNotificationPayloadCache();
    return null;
  }

  String? _resolveCachedNotificationPayload(String payload) {
    final cached = _notificationPayloadCache[payload];
    if (cached != null) {
      return cached;
    }
    return _notificationPayloadLowerCache[payload.toLowerCase()];
  }

  void _invalidateNotificationPayloadCache() {
    _notificationPayloadCache.clear();
    _notificationPayloadLowerCache.clear();
    _notificationPayloadCacheReady = false;
  }

  Future<bool> _chatExists(String chatId) async {
    final db = await database;
    return (await db.getChat(chatId)) != null;
  }

  Future<void> _refreshNotificationPayloadCache() {
    final existing = _notificationPayloadCacheFuture;
    if (existing != null) {
      return existing;
    }
    final future = _loadNotificationPayloadCache();
    _notificationPayloadCacheFuture = future;
    return future.whenComplete(() {
      _notificationPayloadCacheFuture = null;
    });
  }

  Future<void> _loadNotificationPayloadCache() async {
    final db = await database;
    final chats = await db.getChats(
      start: _notificationPayloadLookupStart,
      end: _notificationPayloadLookupEnd,
    );
    final chatIds = chats.map((chat) => chat.chatId);
    _buildNotificationPayloadCache(chatIds);
  }

  void _buildNotificationPayloadCache(Iterable<String> chatIds) {
    _notificationPayloadCache
      ..clear()
      ..addEntries(
        chatIds.map((chatId) {
          final encoded = _notificationPayloadCodec.encodeChatId(chatId);
          if (encoded == null) {
            return null;
          }
          return MapEntry(encoded, chatId);
        }).whereType<MapEntry<String, String>>(),
      );
    _notificationPayloadLowerCache
      ..clear()
      ..addEntries(
        chatIds.map((chatId) {
          final normalized = chatId.trim();
          if (normalized.isEmpty) {
            return null;
          }
          return MapEntry(normalized.toLowerCase(), normalized);
        }).whereType<MapEntry<String, String>>(),
      );
    _notificationPayloadCacheReady = true;
  }

  @override
  void configureEventHandlers(EventManager<mox.XmppEvent> manager) {
    manager.registerHandler<mox.ConnectionStateChangedEvent>((event) async {
      if (event.state != ConnectionState.connected) {
        _setConnectionState(event.state);
      }
      if (event.before == ConnectionState.connected &&
          event.state == ConnectionState.notConnected) {
        await _requestReconnectAfterUnexpectedDisconnect();
      }
    });
    super.configureEventHandlers(manager);
    manager
      ..registerHandler<XmppOperationEvent>((event) async {
        emitXmppOperation(event);
      })
      ..registerHandler<mox.StanzaAckedEvent>((event) async {
        final accountJid = myJid;
        if (accountJid != null) {
          await _applyStreamAcknowledgment(event, accountJid);
        }
      })
      ..registerHandler<mox.ResourceBoundEvent>((event) async {
        _xmppLogger.info('Bound resource: ${event.resource}...');
        final currentJid = _myJid;
        if (currentJid != null) {
          final boundJid = currentJid.toBare().withResource(event.resource);
          _myJid = boundJid;
          if (_connection.hasConnectionSettings) {
            final settings = _connection.connectionSettings;
            _connection.connectionSettings = XmppConnectionSettings(
              jid: boundJid,
              password: settings.password,
              host: settings.host,
              port: settings.port,
              endpointSecurity: settings.endpointSecurity,
            );
          }
        }

        await _dbOp<XmppStateStore>(
          (ss) => ss.write(key: resourceStorageKey, value: event.resource),
        );
      })
      ..registerHandler<mox.NewFASTTokenReceivedEvent>((event) async {
        _xmppLogger.fine('Saving FAST token.');
        await _dbOp<XmppStateStore>(
          (ss) => ss.write(key: fastTokenStorageKey, value: event.token.token),
        );
        _xmppLogger.fine('FAST token persisted.');
      })
      ..registerHandler<mox.NonRecoverableErrorEvent>((event) async {
        if (event.error is mox.IncomingStanzaQueueOverflowError) {
          if (await _recoverFromIncomingStanzaQueueOverflow()) {
            return;
          }
          _xmppLogger.info(
            'Incoming stanza queue overflow recovery reconnect was not accepted.',
          );
        }
        if (event.error is mox.StreamUndefinedConditionError) {
          if (!await _recoverFromStreamUndefinedCondition()) {
            _xmppLogger.info(
              'Stream undefined condition recovery reconnect was not accepted.',
            );
          }
          return;
        }
        if (event.error is mox.StreamConflictError &&
            await _recoverFromReconnectStreamConflict()) {
          return;
        }
        if (event.error case final _NonRecoverableSaslError saslError) {
          if (saslError.inner is mox.SaslUnspecifiedError) {
            if (!await _recoverFromAmbiguousSaslFailure()) {
              _xmppLogger.info(
                'Ambiguous SASL failure recovery reconnect was not accepted.',
              );
            }
            return;
          }
        }

        final authenticationFailureJid =
            _sessionReconnectEnabled &&
                !_connectInFlight &&
                _isAuthenticationError(event.error)
            ? myJid
            : null;
        await _stopSessionAfterNonRecoverableError(
          authenticationFailureJid: authenticationFailureJid,
        );
      });
  }

  Future<bool> _recoverFromAmbiguousSaslFailure() async {
    _reconnectBlocked = false;
    return requestReconnect(ReconnectTrigger.autoFailure);
  }

  Future<void> _stopSessionAfterNonRecoverableError({
    String? authenticationFailureJid,
  }) async {
    _reconnectBlocked = true;
    _sessionReconnectEnabled = false;
    _setConnectionState(ConnectionState.error);
    try {
      await _connection.setShouldReconnect(false);
    } catch (error, stackTrace) {
      _xmppLogger.fine(_nonRecoverableReconnectDisableLog, error, stackTrace);
    }
    try {
      if (authenticationFailureJid == null) {
        await beforeTerminalForegroundRelease?.call();
      }
    } finally {
      if (_connection.socketWrapper
          case final ForegroundSocketWrapper wrapper) {
        await wrapper.reset();
      }
    }
    if (authenticationFailureJid != null &&
        authenticationFailureJid.isNotEmpty &&
        !_authenticationFailureController.isClosed) {
      _authenticationFailureController.add(authenticationFailureJid);
    }
  }

  Future<bool> _recoverFromReconnectStreamConflict() async {
    if (!_sessionReconnectEnabled) {
      return false;
    }
    if (connectionState == ConnectionState.connected) {
      _xmppLogger.info(
        'Ignoring stale stream conflict after the replacement connected.',
      );
      return true;
    }
    if (_connectInFlight) {
      return false;
    }
    if (!await _connection.isReconnecting()) {
      return false;
    }
    _xmppLogger.info(
      'Recovering active reconnect from a stream conflict with fresh '
      'session state.',
    );
    try {
      final sm = _connection.getManager<XmppStreamManagementManager>();
      await sm?.resetState();
      await sm?.clearPersistedState();
      await _dbOp<XmppStateStore>((stateStore) async {
        await stateStore.delete(key: resourceStorageKey);
      });
    } on XmppException catch (error, stackTrace) {
      _xmppLogger.warning(
        'Failed to clear XMPP resumption state after a reconnect stream '
        'conflict.',
        error,
        stackTrace,
      );
      return false;
    }
    _reconnectBlocked = false;
    _setConnectionState(ConnectionState.notConnected);
    return requestReconnect(ReconnectTrigger.autoFailure);
  }

  Future<void> _requestReconnectAfterUnexpectedDisconnect() async {
    if (!_sessionReconnectEnabled ||
        _reconnectBlocked ||
        _automaticReconnectPaused ||
        _connectInFlight ||
        !_synchronousConnection.isCompleted ||
        !_connection.hasConnectionSettings) {
      return;
    }
    if (await _connection.isReconnecting()) {
      return;
    }
    if (!await requestReconnect(ReconnectTrigger.autoFailure)) {
      _xmppLogger.info(
        'Unexpected disconnect did not start reconnect. '
        '${await _reconnectStateSummary()}',
      );
    }
  }

  @override
  List<mox.XmppManagerBase> get featureManagers {
    final managers = super.featureManagers
      ..addAll([
        XmppStreamManagementManager(owner: this),
        (mox.DiscoManager([
          mox.Identity(
            category: 'client',
            type: _capability.discoClient,
            name: appDisplayName,
          ),
        ])..addFeatures(discoFeatures)),
        XmppKeepAliveManager(),
        _AxiEntityCapabilitiesManager(
          entityCapabilitiesNode,
          shouldIgnoreJid: _shouldIgnoreEntityCapabilityJid,
        ),
        mox.CSIManager(),
        mox.CryptographicHashManager(),
        mox.OccupantIdManager(),
        MucJoinBootstrapManager(),
      ]);

    return managers;
  }

  bool _shouldIgnoreEntityCapabilityJid(mox.JID jid) {
    if (jid.resource.isNotEmpty) {
      final local = jid.local.trim();
      if (local.isNotEmpty) {
        final jidDomain = jid.domain.trim().toLowerCase();
        final accountDomain = _myJid?.domain.trim().toLowerCase();
        if (accountDomain != null &&
            accountDomain.isNotEmpty &&
            jidDomain == accountDomain) {
          return true;
        }
        if (jidDomain == EndpointConfig.defaultDomain.trim().toLowerCase()) {
          return true;
        }
      }
      return false;
    }
    return _normalizeSupportedMucServiceHost(jid.domain) != null;
  }

  @override
  String? get username => _myJid?.local;

  @override
  String? get resource => _myJid?.resource;

  String? get boundResource =>
      _hasInitializedConnection && _connection.hasConnectionSettings
      ? _connection.connectionSettings.jid.resource
      : null;

  bool get connected => connectionState == mox.XmppConnectionState.connected;

  bool get hasConnectionSettings =>
      _hasInitializedConnection && _connection.hasConnectionSettings;

  bool get databasesInitialized =>
      _stateStore.isCompleted && _database.isCompleted;

  bool get hasInMemoryReconnectContext =>
      !_reconnectBlocked &&
      _synchronousConnection.isCompleted &&
      hasConnectionSettings &&
      databasesInitialized;

  BookmarksManager? get bookmarksManager => _hasInitializedConnection
      ? _connection.getManager<BookmarksManager>()
      : null;

  @override
  ConversationIndexManager? get conversationIndexManager =>
      _hasInitializedConnection
      ? _connection.getManager<ConversationIndexManager>()
      : null;

  @override
  bool get needsReset =>
      super.needsReset ||
      _myJid != null ||
      _eventSubscription != null ||
      _messageSubscription != null ||
      _stateStore.isCompleted ||
      _database.isCompleted ||
      _synchronousConnection.isCompleted;

  StreamSubscription<mox.XmppEvent>? _eventSubscription;
  StreamSubscription<Message>? _messageSubscription;
  Set<Future<void>> _messageNotificationJobs = <Future<void>>{};

  @override
  ConnectionState get connectionState => _connectionState;
  var _connectionState = ConnectionState.notConnected;
  final _syncedEditsReady = ValueNotifier(false);
  ValueListenable<bool> get syncedEditsReady => _syncedEditsReady;

  @override
  bool get protocolActionsReady =>
      _connectionState == ConnectionState.connected &&
      _streamNegotiationsDone.isCompleted;

  @override
  Stream<ConnectionState> get connectivityStream => _connectivityStream.stream;
  StreamController<ConnectionState> _connectivityStream =
      StreamController<ConnectionState>.broadcast();
  Completer<void> _streamNegotiationsDone = Completer<void>();
  Timer? _connectingWatchdogTimer;
  final LinkedHashMap<Object, XmppBootstrapOperation> _bootstrapOperations =
      LinkedHashMap<Object, XmppBootstrapOperation>();
  final _activeBootstrapOperations = <Object, _ActiveBootstrapOperation>{};

  @override
  Future<void>? get _activeMamBootstrapOperation =>
      _activeBootstrapOperations[_mamGlobalBootstrapOperationName]?.future;

  ({Future<_XmppBootstrapRunResult> result, XmppManualRefreshReport? report})?
  _manualBootstrap;
  final Map<Object, String> _activeBootstrapOperationNames = <Object, String>{};
  @override
  int _bootstrapOperationEpoch = 0;

  static const _nonRecoverableReconnectDisableLog =
      'Failed to disable reconnection after non-recoverable error.';
  static const _reconnectEnableFailedLog =
      'Failed to enable reconnection before requesting reconnect.';

  void _setConnectionState(
    ConnectionState state, {
    bool scheduleConnectingWatchdog = true,
  }) {
    if (state == ConnectionState.connecting && scheduleConnectingWatchdog) {
      _scheduleConnectingWatchdog();
    } else if (state != ConnectionState.connecting) {
      _cancelConnectingWatchdog();
    }

    if (_connectionState == state) {
      return;
    }

    _connectionState = state;
    if (!_connectivityStream.isClosed) {
      _connectivityStream.add(state);
    }

    if (state != ConnectionState.connected) {
      _negotiatedForegroundWorkerGeneration = null;
      _clearMamNegotiationState();
      _clearSelfAvatarNegotiationState();
      _invalidateBootstrapOperations();
      if (_streamNegotiationsDone.isCompleted) {
        _streamNegotiationsDone = Completer<void>();
      }
    }

    _syncedEditsReady.value = protocolActionsReady;
    _pingController.setConnected(state == ConnectionState.connected);
    _emitSelfAvatarHydrating();
  }

  void _scheduleConnectingWatchdog() {
    _connectingWatchdogTimer?.cancel();
    _connectingWatchdogTimer = Timer(_connectingWatchdogTimeout, () {
      _connectingWatchdogTimer = null;
      fireAndForget(
        _handleConnectingWatchdogTimeout,
        operationName: 'XmppService.connectingWatchdog',
      );
    });
  }

  void _cancelConnectingWatchdog() {
    _connectingWatchdogTimer?.cancel();
    _connectingWatchdogTimer = null;
  }

  void _refreshConnectingWatchdogIfActive() {
    if (_connectingWatchdogTimer == null) {
      return;
    }
    _scheduleConnectingWatchdog();
  }

  Future<void> _handleConnectingWatchdogTimeout() async {
    if (connectionState != ConnectionState.connecting) {
      return;
    }
    if (_streamNegotiationsDone.isCompleted) {
      _setConnectionState(ConnectionState.connected);
      await _connection.completeReconnect();
      return;
    }

    final activity = _connection.reconnectionPolicy.reconnectActivity;
    if (activity.shouldKeepConnectingWatchdogAlive) {
      _scheduleConnectingWatchdog();
      return;
    }
    if (activity == XmppReconnectActivity.awaitingNegotiation) {
      await _connection.reconnectionPolicy.onFailure();
    }
    if (activity.shouldClearStaleConnecting) {
      _setConnectionState(ConnectionState.notConnected);
    }
  }

  Future<void> _handleXmppEvent(mox.XmppEvent event) async {
    try {
      final manager = _eventManager;
      if (event is mox.StreamNegotiationsDoneEvent) {
        final epoch = _bootstrapOperationEpoch;
        await _handleRootStreamNegotiationsDone(event, epoch);
        if (_bootstrapRunAborted(epoch)) return;
      }
      await manager.executeHandlers(event);
    } on XmppException catch (error, stackTrace) {
      _xmppLogger.warning(
        'XMPP event operation failed for ${event.runtimeType}: ${error.runtimeType}.',
        error.runtimeType,
        stackTrace,
      );
    } on DraftMutationException catch (error, stackTrace) {
      _xmppLogger.warning(
        'XMPP event operation failed for ${event.runtimeType}: ${error.runtimeType}.',
        error.runtimeType,
        stackTrace,
      );
    }
  }

  Future<void> _handleRootStreamNegotiationsDone(
    mox.StreamNegotiationsDoneEvent event,
    int epoch,
  ) async {
    _ensureNetworkAvailabilityListener();
    if (_bootstrapOperations.containsKey(_mamGlobalBootstrapOperationName)) {
      if (_bootstrapOperations.containsKey(
            _blocklistFetchOnLoginOperationName,
          ) &&
          (_archiveBlocklist == null || _archiveBlocklist!.isCompleted)) {
        _archiveBlocklist = Completer<bool>();
      }
      _scheduledMamCatchUp ??= Completer<Completer<MamGlobalSyncOutcome>?>();
    }
    _hasMamNegotiatedStream = true;
    _mamNegotiationResumed = event.resumed;
    _mamGlobalSyncCompletedSinceConnect = false;
    _outboundPinMutationsByStanzaId.clear();
    _negotiatedForegroundWorkerGeneration = usingForegroundSocket
        ? AndroidMessagingRuntime.instance.workerGeneration.value
        : null;
    _setConnectionState(ConnectionState.connected);
    await _setClientState(_clientLifecycleActive, force: !event.resumed);
    if (_bootstrapRunAborted(epoch)) return;
    if (!_streamNegotiationsDone.isCompleted) {
      _streamNegotiationsDone.complete();
    }
    _syncedEditsReady.value = protocolActionsReady;
    await _connection.completeReconnect();
    if (_bootstrapRunAborted(epoch)) return;
    scheduleForegroundNotificationSnapshotPublish();
    if (_connection.carbonsEnabled != true) {
      unawaited(_enableCarbonsAfterNegotiation(_connection, epoch));
    }
    final trigger = event.resumed
        ? XmppBootstrapTrigger.resumedNegotiation
        : XmppBootstrapTrigger.fullNegotiation;
    if (_bootstrapOperations.values.any(
      (operation) => operation.triggers.contains(trigger),
    )) {
      unawaited(
        fireAndForget(
          () => _runBootstrapOperations(trigger),
          operationName: 'XmppService.runBootstrapOperations',
        ),
      );
    }
  }

  Future<void> _enableCarbonsAfterNegotiation(
    XmppConnection connection,
    int epoch,
  ) async {
    _xmppLogger.info('Enabling carbons...');
    try {
      final activation = connection.enableCarbons().then((enabled) {
        if (_bootstrapRunAborted(epoch)) return;
        if (!enabled) {
          _xmppLogger.warning('Failed to enable carbons.');
          return;
        }
        unawaited(
          fireAndForget(
            () => _catchUpAfterCarbons(epoch),
            operationName: 'MessageService.catchUpAfterCarbons',
          ),
        );
      });
      await activation.timeout(
        const Duration(seconds: 20),
        onTimeout: () {
          if (!_bootstrapRunAborted(epoch)) {
            _xmppLogger.warning('Timed out waiting for carbons activation.');
          }
        },
      );
    } on Exception catch (error, stackTrace) {
      if (!_bootstrapRunAborted(epoch)) {
        _xmppLogger.warning('Failed to enable carbons.', error, stackTrace);
      }
    }
  }

  @override
  XmppForegroundSocketState get foregroundSocketState {
    if (!_hasInitializedConnection) {
      return XmppForegroundSocketState.uninitialized;
    }
    return _connection.socketWrapper is ForegroundSocketWrapper
        ? XmppForegroundSocketState.foreground
        : XmppForegroundSocketState.direct;
  }

  @override
  bool get usingForegroundSocket =>
      foregroundSocketState == XmppForegroundSocketState.foreground;

  String? _negotiatedForegroundWorkerGeneration;
  String? get negotiatedForegroundWorkerGeneration =>
      _negotiatedForegroundWorkerGeneration;

  @override
  void resetBootstrapOperations() {
    _invalidateBootstrapOperations();
    _bootstrapOperations.clear();
  }

  @override
  void registerBootstrapOperation(XmppBootstrapOperation operation) {
    final existing = _bootstrapOperations[operation.key];
    if (existing != null) {
      throw StateError(
        'Duplicate XMPP bootstrap operation key: ${operation.key}',
      );
    }
    _bootstrapOperations[operation.key] = operation;
  }

  @override
  Future<void> runBootstrapOperations(XmppBootstrapTrigger trigger) async {
    await _runBootstrapOperations(trigger);
  }

  Future<_XmppBootstrapRunResult> _runBootstrapOperations(
    XmppBootstrapTrigger trigger, {
    Map<Object, _ActiveBootstrapOperation> joined = const {},
    bool historyReady = false,
  }) async {
    final operations =
        _bootstrapOperations.values
            .where((operation) => operation.triggers.contains(trigger))
            .toList(growable: false)
          ..sort((left, right) => left.priority.compareTo(right.priority));
    _xmppLogger.fine(
      'XMPP bootstrap run requested: '
      'trigger=$trigger '
      'operationCount=${operations.length} '
      'connectionState=$connectionState '
      'activeOperations=${_describeActiveBootstrapOperations()}.',
    );
    if (connectionState != ConnectionState.connected) {
      _xmppLogger.fine(
        'XMPP bootstrap run skipped: '
        'trigger=$trigger '
        'connectionState=$connectionState.',
      );
      return const _XmppBootstrapRunResult(
        aborted: true,
        failedOperationCount: 0,
      );
    }
    if (operations.isEmpty) {
      _xmppLogger.fine('XMPP bootstrap run completed: trigger=$trigger empty.');
      return const _XmppBootstrapRunResult(
        aborted: false,
        failedOperationCount: 0,
      );
    }
    final runEpoch = _bootstrapOperationEpoch;
    final completedOperations = <Object, _XmppBootstrapOperationOutcome>{};
    final laneOutcomes = <Object, Map<int, _XmppBootstrapOperationOutcome>>{};
    try {
      _xmppLogger.fine(
        'XMPP bootstrap run started: '
        'trigger=$trigger '
        'operationCount=${operations.length}.',
      );
      final scheduled = <Object, Future<void>>{};
      if (historyReady &&
          operations.any(
            (operation) =>
                operation.startAfter.contains(_mamGlobalBootstrapOperationName),
          )) {
        final archive =
            _activeBootstrapOperations[_mamGlobalBootstrapOperationName] ??
            joined[_mamGlobalBootstrapOperationName];
        final report =
            operations.any(
              (operation) =>
                  !operation.finishAfterManualRefresh &&
                  operation.startAfter.contains(
                    _mamGlobalBootstrapOperationName,
                  ),
            )
            ? XmppManualRefreshReport.current
            : null;
        scheduled[_mamGlobalBootstrapOperationName] = archive == null
            ? Future<void>.value()
            : report?.waitForArchiveImport(archive.future) ?? archive.future;
      }
      var previousPriorities = Future<void>.value();
      var index = 0;
      while (index < operations.length) {
        final priority = operations[index].priority;
        final futures = <Future<void>>[previousPriorities];
        while (index < operations.length &&
            operations[index].priority == priority) {
          final operation = operations[index++];
          final background =
              trigger == XmppBootstrapTrigger.manualRefresh &&
              operation.finishAfterManualRefresh;
          final ready = operation.startAfter.isEmpty
              ? previousPriorities
              : Future.wait<void>([
                  for (final key in operation.startAfter)
                    scheduled[key] ?? previousPriorities,
                ]);
          final future = ready
              .then(
                (_) => _startBootstrapOperationIfAllowed(
                  operation,
                  joined: joined[operation.key],
                  runEpoch: runEpoch,
                  completedOperations: completedOperations,
                  laneOutcomes: laneOutcomes,
                  background: background,
                ),
              )
              .onError<Exception>((_, _) {
                completedOperations.putIfAbsent(
                  operation.key,
                  () => _XmppBootstrapOperationOutcome.failed,
                );
              });
          scheduled[operation.key] = future;
          if (!background) futures.add(future);
        }
        previousPriorities = Future.wait<void>(futures);
      }
      await previousPriorities;
    } finally {
      _xmppLogger.fine(
        'XMPP bootstrap run completed: '
        'trigger=$trigger '
        'aborted=${_bootstrapRunAborted(runEpoch)} '
        'activeOperations=${_describeActiveBootstrapOperations()}.',
      );
    }
    return _bootstrapRunResultFor(
      operations: trigger == XmppBootstrapTrigger.manualRefresh
          ? operations.where((operation) => !operation.finishAfterManualRefresh)
          : operations,
      completedOperations: completedOperations,
      aborted: _bootstrapRunAborted(runEpoch),
    );
  }

  _XmppBootstrapRunResult _bootstrapRunResultFor({
    required Iterable<XmppBootstrapOperation> operations,
    required Map<Object, _XmppBootstrapOperationOutcome> completedOperations,
    required bool aborted,
  }) {
    final operationKeys = operations.map((operation) => operation.key).toSet();
    final failedOperationCount = completedOperations.entries
        .where(
          (entry) =>
              operationKeys.contains(entry.key) &&
              entry.value == _XmppBootstrapOperationOutcome.failed,
        )
        .length;
    return _XmppBootstrapRunResult(
      aborted: aborted,
      failedOperationCount: failedOperationCount,
    );
  }

  XmppPubSubOperation? _bootstrapFailureOperation(Object key) => switch (key) {
    _addressBlockSnapshotBootstrapOperationName ||
    _addressBlockFlushPendingOperationName => XmppPubSubOperation(
      addressBlockPubSubNode,
      XmppOperationKind.pubSubAddressBlock,
    ),
    _mucBookmarksBootstrapOperationName => XmppPubSubOperation(
      bookmarksNodeXmlns,
      XmppOperationKind.pubSubBookmarks,
    ),
    _avatarRosterRefreshOperationName ||
    _avatarConversationRefreshOperationName => XmppPubSubOperation(
      mox.userAvatarMetadataXmlns,
      XmppOperationKind.pubSubAvatarMetadata,
    ),
    _draftSyncSnapshotBootstrapOperationName => XmppPubSubOperation(
      draftsPubSubNode,
      XmppOperationKind.pubSubDrafts,
    ),
    ChatsService._conversationIndexBootstrapOperationName =>
      XmppPubSubOperation(
        conversationIndexNode,
        XmppOperationKind.pubSubConversations,
      ),
    _personalCalendarSnapshotBootstrapOperationName => XmppPubSubOperation(
      calendarSnapshotPubSubNode,
      XmppOperationKind.pubSubCalendarSnapshot,
    ),
    ChatsService._chatSettingsBootstrapOperationName => XmppPubSubOperation(
      chatSettingsPubSubNode,
      XmppOperationKind.pubSubFetch,
    ),
    _contactSyncSnapshotBootstrapOperationName => XmppPubSubOperation(
      contactsPubSubNode,
      XmppOperationKind.pubSubFetch,
    ),
    _messageCollectionSyncSnapshotBootstrapOperationName => XmppPubSubOperation(
      folderCatalogNode,
      XmppOperationKind.pubSubFetch,
    ),
    'ReminderSyncService.sync' ||
    'ReminderSyncService.refresh' => XmppPubSubOperation(
      RemindersPubSubManager.node,
      XmppOperationKind.pubSubFetch,
    ),
    'MeetingAttendanceSyncService.sync' => XmppPubSubOperation(
      MeetingAttendancePubSubManager.node,
      XmppOperationKind.pubSubFetch,
    ),
    _mdsDisplayedSyncSnapshotBootstrapOperationName => XmppPubSubOperation(
      mdsDisplayedPubSubNode,
      XmppOperationKind.pubSubFetch,
    ),
    _ => null,
  };

  void _recordManualBootstrapFailure(
    Set<XmppPubSubOperation> observed,
    XmppPubSubOperation? fallback, {
    bool timedOut = false,
  }) {
    final report = XmppManualRefreshReport.current;
    if (report == null) return;
    final operations = observed.isEmpty ? [?fallback] : observed;
    if (operations.isEmpty) report.hasUnattributedFailure = true;
    for (final operation in operations) {
      report.failures.putIfAbsent(
        operation.node,
        () => timedOut ? operation.waitFailure : operation,
      );
    }
  }

  Future<void> _startBootstrapOperationIfAllowed(
    XmppBootstrapOperation operation, {
    required int runEpoch,
    required _ActiveBootstrapOperation? joined,
    required Map<Object, _XmppBootstrapOperationOutcome> completedOperations,
    required Map<Object, Map<int, _XmppBootstrapOperationOutcome>> laneOutcomes,
    required bool background,
  }) async {
    if (_bootstrapRunAborted(runEpoch)) {
      _recordBootstrapOutcome(
        completedOperations: completedOperations,
        laneOutcomes: laneOutcomes,
        operation: operation,
        outcome: _XmppBootstrapOperationOutcome.aborted,
      );
      _xmppLogger.fine('${operation.operationName} aborted.');
      return;
    }
    final operationDiagnosticName = _bootstrapOperationDiagnosticName(
      operation.operationName,
    );
    final completed = completedOperations[operation.key];
    if (completed == _XmppBootstrapOperationOutcome.success ||
        completed == _XmppBootstrapOperationOutcome.aborted) {
      return;
    }
    if (!_canRunBootstrapOperation(laneOutcomes, operation)) {
      _recordBootstrapOutcome(
        completedOperations: completedOperations,
        laneOutcomes: laneOutcomes,
        operation: operation,
        outcome: _XmppBootstrapOperationOutcome.skipped,
      );
      _xmppLogger.fine(
        '$operationDiagnosticName skipped due to unmet lane prerequisites.',
      );
      return;
    }
    try {
      await _startBootstrapOperation(
        operation,
        runEpoch: runEpoch,
        joined: joined,
        background: background,
      );
      if (_bootstrapRunAborted(runEpoch)) {
        throw XmppAbortedException();
      }
      _recordBootstrapOutcome(
        completedOperations: completedOperations,
        laneOutcomes: laneOutcomes,
        operation: operation,
        outcome: _XmppBootstrapOperationOutcome.success,
      );
    } on XmppAbortedException {
      _recordBootstrapOutcome(
        completedOperations: completedOperations,
        laneOutcomes: laneOutcomes,
        operation: operation,
        outcome: _XmppBootstrapOperationOutcome.aborted,
      );
      rethrow;
    } on Exception {
      _recordBootstrapOutcome(
        completedOperations: completedOperations,
        laneOutcomes: laneOutcomes,
        operation: operation,
        outcome: _XmppBootstrapOperationOutcome.failed,
      );
      rethrow;
    }
  }

  bool _canRunBootstrapOperation(
    Map<Object, Map<int, _XmppBootstrapOperationOutcome>> laneOutcomes,
    XmppBootstrapOperation operation,
  ) {
    final lane = operation.lane;
    if (lane == null) {
      return true;
    }
    final lowerPriorities = _bootstrapOperations.values
        .where(
          (candidate) =>
              candidate.lane == lane && candidate.priority < operation.priority,
        )
        .map((candidate) => candidate.priority)
        .toSet();
    if (lowerPriorities.isEmpty) {
      return true;
    }
    final outcomes = laneOutcomes[lane];
    if (outcomes == null) {
      return false;
    }
    for (final priority in lowerPriorities) {
      if (outcomes[priority] != _XmppBootstrapOperationOutcome.success) {
        return false;
      }
    }
    return true;
  }

  void _recordBootstrapOutcome({
    required Map<Object, _XmppBootstrapOperationOutcome> completedOperations,
    required Map<Object, Map<int, _XmppBootstrapOperationOutcome>> laneOutcomes,
    required XmppBootstrapOperation operation,
    required _XmppBootstrapOperationOutcome outcome,
  }) {
    completedOperations[operation.key] = outcome;
    final lane = operation.lane;
    if (lane == null) {
      return;
    }
    final outcomes = laneOutcomes.putIfAbsent(
      lane,
      () => <int, _XmppBootstrapOperationOutcome>{},
    );
    outcomes[operation.priority] = outcome;
  }

  void _invalidateBootstrapOperations() {
    _xmppLogger.fine(
      'XMPP bootstrap operations invalidated: '
      'activeOperations=${_describeActiveBootstrapOperations()}.',
    );
    _releaseArchiveBlocklist();
    _bootstrapOperationEpoch++;
    _mamCatchUpPendingCarbons = false;
    _scheduledMamCatchUp?.complete(null);
    _scheduledMamCatchUp = null;
    _activeMamBootstrapResult = null;
    _manualBootstrap = null;
    _pendingManualMamOperation = null;
    _activeBootstrapOperations.clear();
    _activeBootstrapOperationNames.clear();
  }

  @override
  bool _bootstrapRunAborted(int runEpoch) =>
      runEpoch != _bootstrapOperationEpoch ||
      connectionState != ConnectionState.connected;

  String _describeActiveBootstrapOperations() {
    if (_activeBootstrapOperationNames.isEmpty) {
      return 'none';
    }
    final names = _activeBootstrapOperationNames.values.toList(growable: false)
      ..sort();
    return names.join(', ');
  }

  String _bootstrapOperationDiagnosticName(String operationName) =>
      operationName.replaceAll('.', ' ');

  Future<void> _startBootstrapOperation(
    XmppBootstrapOperation operation, {
    required int runEpoch,
    _ActiveBootstrapOperation? joined,
    required bool background,
  }) {
    Future<void> join(
      Future<void> future,
      Set<XmppPubSubOperation> observed,
      XmppPubSubOperation? fallback,
    ) async {
      try {
        await future;
      } on XmppAbortedException {
        rethrow;
      } on Exception {
        _recordManualBootstrapFailure(observed, fallback);
        rethrow;
      }
      if (observed.isNotEmpty) {
        _recordManualBootstrapFailure(observed, fallback);
      }
    }

    final existing = _activeBootstrapOperations[operation.key] ?? joined;
    if (existing != null) {
      if (operation.key == _mamGlobalBootstrapOperationName) {
        _joinScheduledMamCatchUp();
      }
      final report = XmppManualRefreshReport.current;
      if (background) {
        existing.activity.showForManualRefresh(
          emitXmppOperation,
          retainFailureUntil: report?.retainFailureUntil,
        );
        return existing.future;
      }
      if (report != null) existing.activity.join(report, emitXmppOperation);
      return join(
        existing.future,
        existing.activity.operations,
        existing.fallback,
      );
    }
    final fallback = _bootstrapFailureOperation(operation.key);
    final activity = XmppBootstrapActivity(
      isCurrent: () => !_bootstrapRunAborted(runEpoch),
      accountJid: validatedBareAddress(myJid),
      group: switch (fallback?.kind) {
        XmppOperationKind.pubSubAddressBlock ||
        XmppOperationKind.pubSubBookmarks ||
        XmppOperationKind.pubSubDrafts ||
        XmppOperationKind.pubSubConversations => fallback,
        XmppOperationKind.pubSubFetch when operation.finishAfterManualRefresh =>
          fallback,
        _ => null,
      },
    );
    if (background) activity.showForManualRefresh(emitXmppOperation);
    final operationDiagnosticName = _bootstrapOperationDiagnosticName(
      operation.operationName,
    );
    late final Future<void> future;
    future = Future<void>.microtask(() async {
      final timer = Stopwatch()..start();
      try {
        if (_bootstrapRunAborted(runEpoch)) {
          throw XmppAbortedException();
        }
        _activeBootstrapOperationNames[operation.key] = operationDiagnosticName;
        SafeLogging.traceRefresh('start $operationDiagnosticName');
        _xmppLogger.fine('$operationDiagnosticName started.');
        if (background) {
          await runZoned(
            () => activity.run(operation.run),
            zoneValues: {XmppManualRefreshReport: null},
          );
        } else {
          await activity.run(operation.run);
        }
        if (_bootstrapRunAborted(runEpoch)) {
          throw XmppAbortedException();
        }
        _xmppLogger.fine('$operationDiagnosticName completed.');
      } on XmppAbortedException {
        _xmppLogger.fine('$operationDiagnosticName aborted.');
        rethrow;
      } on Exception catch (error, stackTrace) {
        if (SafeLogging.refreshDiagnosticsEnabled) {
          final cause = error is XmppException ? error.wrapped : error;
          SafeLogging.traceRefresh(
            'failed $operationDiagnosticName cause=${cause.runtimeType} stack=${stackTrace.toString().split('\n').take(8).join(' ')}',
          );
        }
        _xmppLogger.fine('$operationDiagnosticName failed.', error, stackTrace);
        rethrow;
      } finally {
        SafeLogging.traceRefresh(
          'end $operationDiagnosticName ms=${timer.elapsedMilliseconds}',
        );
        final current = _activeBootstrapOperations[operation.key];
        if (identical(current?.future, future)) {
          if (operation.key == _mamGlobalBootstrapOperationName) {
            _activeMamBootstrapResult = null;
          }
          _activeBootstrapOperations.remove(operation.key);
          _activeBootstrapOperationNames.remove(operation.key);
        }
      }
    });
    _activeBootstrapOperations[operation.key] = _ActiveBootstrapOperation(
      future,
      activity,
      fallback,
    );
    return background ? future : join(future, activity.operations, fallback);
  }

  var _synchronousConnection = Completer<void>();
  bool _sessionReconnectEnabled = false;
  bool _connectInFlight = false;
  XmppConnection? _loginConnection;
  bool _reconnectBlocked = false;
  bool get reconnectBlocked => _reconnectBlocked;
  Future<void> Function()? beforeTerminalForegroundRelease;
  bool _automaticReconnectPaused = false;
  var _foregroundServiceNotificationSent = false;
  var _connectionPasswordPreHashed = false;
  final Set<int> _timeoutErrorCodes = {60, 110, 10060};
  final int _staleConnectionTimeoutThreshold = 3;
  var _consecutiveConnectTimeouts = 0;
  var _demoSeedAttempted = false;
  var _demoOfflineMode = false;

  Future<String> _reconnectStateSummary() async {
    final bool policyReconnecting = await _connection.isReconnecting();
    final bool policyShouldReconnect = await _connection.reconnectionPolicy
        .getShouldReconnect();
    final AppLifecycleState? lifecycleState =
        SchedulerBinding.instance.lifecycleState;
    return 'connectionState=$connectionState '
        'sessionReconnectEnabled=$_sessionReconnectEnabled '
        'reconnectBlocked=$_reconnectBlocked '
        'automaticReconnectPaused=$_automaticReconnectPaused '
        'connectInFlight=$_connectInFlight '
        'policyReconnecting=$policyReconnecting '
        'policyShouldReconnect=$policyShouldReconnect '
        'lifecycle=$lifecycleState '
        'hasSettings=${_connection.hasConnectionSettings}';
  }

  @override
  Future<void> authenticateCurrentSession(
    String principalJid, {
    required Duration timeout,
    required Future<void> cancelled,
  }) async {
    final epoch = _lifecycleEpoch;
    if (myJid != principalJid) throw XmppAbortedException();
    if (connected && protocolActionsReady) return;
    final operation = () async {
      await requestReconnect(ReconnectTrigger.resume);
      if (epoch != _lifecycleEpoch || myJid != principalJid) {
        throw XmppAbortedException();
      }
      if (!protocolActionsReady) await _streamNegotiationsDone.future;
      if (epoch != _lifecycleEpoch ||
          myJid != principalJid ||
          !connected ||
          !protocolActionsReady) {
        throw XmppAbortedException();
      }
    }();
    try {
      await Future.any<void>([
        operation,
        cancelled.then<void>((_) => throw XmppAbortedException()),
      ]).timeout(timeout);
    } on TimeoutException catch (error) {
      throw XmppNetworkException(error);
    }
  }

  @override
  Future<String?> connect({
    required String jid,
    required String password,
    required String databasePrefix,
    required String databasePassphrase,
    bool preHashed = false,
    bool reuseExistingSession = false,
    bool forceFreshAuthentication = false,
  }) async {
    _reconnectBlocked = false;
    _automaticReconnectPaused = false;
    _ensureNetworkAvailabilityListener();
    if (_synchronousConnection.isCompleted && connected) {
      throw XmppAlreadyConnectedException();
    }
    if (needsReset && !reuseExistingSession) await _reset();
    _databasePrefix = databasePrefix;
    if (!_synchronousConnection.isCompleted) {
      _synchronousConnection.complete();
    }

    final epoch = _lifecycleEpoch;
    return await deferToError(
      defer: (error) async {
        if (epoch == _lifecycleEpoch) await _reset(error);
      },
      operation: () async {
        final attemptForeground = withForeground;
        try {
          return await _establishConnection(
            epoch: epoch,
            jid: jid,
            password: password,
            databasePrefix: databasePrefix,
            databasePassphrase: databasePassphrase,
            preHashed: preHashed,
            forceFreshAuthentication: forceFreshAuthentication,
          );
        } on ForegroundServiceUnavailableException catch (error, stackTrace) {
          _ensureConnectionEpoch(epoch);
          if (!attemptForeground) {
            rethrow;
          }

          _xmppLogger.warning(
            'Foreground service unavailable, switching to direct socket.',
            error,
            stackTrace,
          );

          await _disposeForegroundConnectionAttempt(_connection);
          _ensureConnectionEpoch(epoch);

          if (!_foregroundServiceNotificationSent) {
            try {
              await _notificationService
                  .sendBackgroundConnectionDisabledNotification();
            } catch (error, stackTrace) {
              _xmppLogger.warning(
                _foregroundNotificationFailedLog,
                error,
                stackTrace,
              );
            }
            _ensureConnectionEpoch(epoch);
            _foregroundServiceNotificationSent = true;
          }

          final saltedPassword = await _establishConnection(
            epoch: epoch,
            connectionOverride: XmppConnection(),
            jid: jid,
            password: password,
            databasePrefix: databasePrefix,
            databasePassphrase: databasePassphrase,
            preHashed: preHashed,
            forceFreshAuthentication: forceFreshAuthentication,
          );
          return saltedPassword;
        }
      },
    );
  }

  void _ensureConnectionEpoch(int epoch) {
    if (epoch != _lifecycleEpoch) throw XmppAbortedException();
  }

  static const _foregroundSocketWarmupClientId =
      '${foregroundClientXmpp}_warmup';
  static const String _foregroundNotificationFailedLog =
      'Failed to send foreground migration notification.';

  String _socketWrapperLabel([XmppConnection? connection]) {
    if (connection == null &&
        foregroundSocketState == XmppForegroundSocketState.uninitialized) {
      return XmppForegroundSocketState.uninitialized.name;
    }
    final socketWrapper = (connection ?? _connection).socketWrapper;
    if (socketWrapper is ForegroundSocketWrapper) {
      return 'foreground';
    }
    return socketWrapper.runtimeType.toString();
  }

  String _foregroundMigrationStateSummary({
    AppLifecycleState? lifecycleState,
    XmppConnection? connection,
  }) {
    final lifecycle = lifecycleState ?? _lifecycleStateProvider();
    return 'socket=${_socketWrapperLabel(connection)} '
        'socketState=$foregroundSocketState '
        'serviceActive=${foregroundServiceActive.value} '
        'connectionState=$connectionState '
        'lifecycle=$lifecycle '
        'sessionReconnectEnabled=$_sessionReconnectEnabled '
        'connectInFlight=$_connectInFlight '
        'reconnectBlocked=$_reconnectBlocked '
        'hasSettings=$hasConnectionSettings '
        'messageSubscription=${_messageSubscription != null}';
  }

  void _logForegroundMigrationSkip(
    String reason, {
    AppLifecycleState? lifecycleState,
  }) {
    _xmppLogger.fine(
      'Skipping foreground socket migration: $reason. '
      '${_foregroundMigrationStateSummary(lifecycleState: lifecycleState)}',
    );
  }

  @override
  Future<void> resumeOfflineSession({
    required String jid,
    required String databasePrefix,
    required String databasePassphrase,
    String? password,
    bool preHashed = false,
    void Function()? checkCurrent,
  }) async {
    checkCurrent?.call();
    _reconnectBlocked = false;
    _automaticReconnectPaused = false;
    _sessionReconnectEnabled = false;
    final targetJid = mox.JID.fromString(jid);
    final activeJid = _myJid?.toBare().toString();
    if (activeJid != null && activeJid != targetJid.toBare().toString()) {
      await _reset();
    }
    if (_eventSubscription != null || _messageSubscription != null) {
      await _reset();
    }
    checkCurrent?.call();
    _databasePrefix = databasePrefix;
    if (!_synchronousConnection.isCompleted) {
      _synchronousConnection.complete();
    }
    _setConnection(await _connectionFactory());
    checkCurrent?.call();
    _configureSocketCallbacks();
    _myJid = targetJid;
    if (!_stateStore.isCompleted) {
      _stateStore.complete(
        await _stateStoreFactory(databasePrefix, databasePassphrase),
      );
    }
    if (!_database.isCompleted) {
      _database.complete(
        await _buildDatabase(databasePrefix, databasePassphrase),
      );
    }
    await initializeMessageRequests();
    _notifyDatabaseReloaded();
    checkCurrent?.call();
    await _initializeAvatarEncryption(databasePassphrase);
    checkCurrent?.call();
    _demoOfflineMode = kEnableDemoChats && jid == kDemoSelfJid;
    if (password != null && password.isNotEmpty) {
      _connectionPasswordPreHashed = preHashed;
      await _preparePrincipalReconnect(
        XmppConnectionSettings(jid: targetJid.toBare(), password: password),
        epoch: _lifecycleEpoch,
        checkCurrent: checkCurrent,
      );
      await _attachMessageNotificationSubscription();
      scheduleForegroundNotificationSnapshotPublish();
    }
    _setConnectionState(ConnectionState.notConnected);
    await _seedDemoChatsIfNeeded();
    checkCurrent?.call();
  }

  Future<void> _preparePrincipalReconnect(
    XmppConnectionSettings settings, {
    required int epoch,
    void Function()? checkCurrent,
  }) async {
    final connection = _connection;
    await _attachOmemoActivityStream(settings.jid);
    _ensureConnectionEpoch(epoch);
    await _initConnection(preHashed: _connectionPasswordPreHashed);
    _ensureConnectionEpoch(epoch);
    checkCurrent?.call();
    await _attachXmppEventStream();
    _ensureConnectionEpoch(epoch);
    checkCurrent?.call();
    if (!identical(connection, _connection) || _reconnectBlocked) {
      throw XmppAbortedException();
    }
    connection.connectionSettings = settings;
  }

  Future<String?> _establishConnection({
    XmppConnection? connectionOverride,
    required int epoch,
    required String jid,
    required String password,
    required String databasePrefix,
    required String databasePassphrase,
    required bool preHashed,
    required bool forceFreshAuthentication,
  }) async {
    _ensureConnectionEpoch(epoch);
    final connection = connectionOverride ?? await _connectionFactory();
    if (epoch != _lifecycleEpoch) {
      if (!_hasInitializedConnection || !identical(connection, _connection)) {
        await _disposeForegroundConnectionAttempt(connection);
      }
      throw XmppAbortedException();
    }
    _connectionPasswordPreHashed = preHashed;
    final accountJid = mox.JID.fromString(jid);
    _setConnection(connection);
    _configureSocketCallbacks();
    _xmppLogger.info(
      _connection.socketWrapper is ForegroundSocketWrapper
          ? 'Attempting login with foreground service socket...'
          : 'Attempting login with direct socket...',
    );
    await _attachOmemoActivityStream(accountJid);
    _ensureConnectionEpoch(epoch);

    if (!_stateStore.isCompleted) {
      final store = await _stateStoreFactory(
        databasePrefix,
        databasePassphrase,
      );
      if (epoch != _lifecycleEpoch) {
        await store.close();
        throw XmppAbortedException();
      }
      _stateStore.complete(store);
    }

    _myJid = accountJid;

    _xmppLogger.info('Opening databases before connecting...');
    await _initDatabases(databasePrefix, databasePassphrase, epoch: epoch);
    _ensureConnectionEpoch(epoch);

    await _initConnection(
      preHashed: preHashed,
      forceFreshAuthentication: forceFreshAuthentication,
    );
    _ensureConnectionEpoch(epoch);

    await _attachXmppEventStream();
    _ensureConnectionEpoch(epoch);

    connection.connectionSettings = XmppConnectionSettings(
      jid: accountJid.toBare(),
      password: password,
    );

    _loginConnection = connection;
    _connectInFlight = true;
    late final moxlib.Result<bool, mox.XmppError> result;
    try {
      result = await connection.connect(
        shouldReconnect: false,
        waitForConnection: true,
        waitUntilLogin: true,
      );
      _ensureConnectionEpoch(epoch);
    } finally {
      if (identical(_loginConnection, connection)) _loginConnection = null;
      if (epoch == _lifecycleEpoch) _connectInFlight = false;
    }

    if (result.isType<mox.XmppError>()) {
      final error = result.get<mox.XmppError>();
      _xmppLogger.info('Login failed with error: $error');
      if (_isAuthenticationError(error)) {
        throw XmppAuthenticationException(error is Exception ? error : null);
      }
      throw XmppNetworkException(error is Exception ? error : null);
    }
    if (!result.get<bool>()) {
      _xmppLogger.info('Login rejected by server.');
      throw XmppAuthenticationException();
    }

    _markForegroundServiceActiveForSocketIfNeeded();
    await connection.setShouldReconnect(true);
    _ensureConnectionEpoch(epoch);
    _sessionReconnectEnabled = true;

    await _attachMessageNotificationSubscription();
    _ensureConnectionEpoch(epoch);

    fireAndForget(
      _resolveMamSupportForAccount,
      operationName: 'XmppService.resolveMamSupportForAccount',
    );
    scheduleForegroundNotificationSnapshotPublish();
    fireAndForget(
      _verifyMamSupportOnLogin,
      operationName: 'XmppService.verifyMamSupportOnLogin',
    );

    return connection.saltedPassword;
  }

  Future<void> _attachOmemoActivityStream(mox.JID accountJid) async {
    await _omemoActivitySubscription?.cancel();
    final bareAccountJid = accountJid.toBare();
    _omemoActivitySubscription = _connection.omemoActivityStream.listen((
      event,
    ) {
      emitOmemoActivity(event, accountJid: bareAccountJid.toString());
    });
  }

  Future<void> _attachXmppEventStream() async {
    await _eventSubscription?.cancel();
    _eventSubscription = _connection.asBroadcastStream().listen(
      _handleXmppEvent,
    );
  }

  Future<void> _attachMessageNotificationSubscription() async {
    final jobs = <Future<void>>{};
    final connection = _connection;
    _messageNotificationJobs = jobs;
    await _messageSubscription?.cancel();
    bool isCurrent() =>
        identical(jobs, _messageNotificationJobs) &&
        identical(connection, _connection);
    if (!isCurrent()) return;
    _messageSubscription = _messageStream.stream.listen((message) {
      if (!isCurrent()) return;
      final job = _sendMessageNotification(message, isCurrent: isCurrent);
      jobs.add(job);
      unawaited(_finishMessageNotification(job, jobs));
    });
  }

  Future<void> _finishMessageNotification(
    Future<void> job,
    Set<Future<void>> jobs,
  ) async {
    try {
      await job;
    } on XmppAbortedException {
      return;
    } on XmppException catch (error, stackTrace) {
      _xmppLogger.warning('Message notification failed.', error, stackTrace);
    } on PlatformException catch (error, stackTrace) {
      _xmppLogger.warning('Message notification failed.', error, stackTrace);
    } on MissingPluginException catch (error, stackTrace) {
      _xmppLogger.warning('Message notification failed.', error, stackTrace);
    } finally {
      jobs.remove(job);
    }
  }

  Future<void> _sendMessageNotification(
    Message message, {
    required bool Function() isCurrent,
  }) async {
    if (!isCurrent()) return;
    if (message.displayed || message.isMailPushNotifyMarker) {
      return;
    }
    final storedChat = await _dbOpReturning<XmppDatabase, Chat?>(
      (db) async => db.getChat(message.chatId),
    );
    if (!isCurrent()) return;
    final chat = await applyStoredChatSettings(storedChat);
    if (!isCurrent()) return;
    if (chat != null &&
        chat.accountJid == myJid &&
        _consumeForegroundNotificationForMessage(message)) {
      return;
    }
    if (chat?.spam == true) {
      return;
    }
    final notificationBehavior = chat?.effectiveNotificationBehavior;
    if (notificationBehavior?.isMuted ?? false) {
      return;
    }
    final previewSetting = chat?.notificationPreviewSetting;
    final showPreview = NotificationPreviewSetting.resolveOverride(
      previewSetting,
      _notificationService.notificationPreviewsEnabled,
    );
    final threadKey =
        _notificationPayloadCodec.encodeChatId(message.chatId) ??
        message.chatId.trim();
    if (threadKey.isEmpty) {
      return;
    }
    final isGroupConversation = chat?.type == ChatType.groupChat;
    final notificationAccountJid = chat?.defaultTransport.isXmpp == true
        ? chat?.accountJid
        : myJid;
    final notificationBody = await _notificationBodyForMessage(message);
    if (!isCurrent()) return;
    await _notificationService.sendMessageNotification(
      title: chat?.localizedDisplayName(localizations) ?? message.senderJid,
      body: notificationBody,
      senderName: _notificationSenderName(chat: chat, message: message),
      senderKey: message.senderJid,
      conversationTitle: _notificationConversationTitle(
        chat: chat,
        message: message,
      ),
      sentAt: message.timestamp,
      isGroupConversation: isGroupConversation,
      extraConditions: [!message.isFromAccount(notificationAccountJid)],
      ignoreChannelMute: notificationBehavior?.isAlwaysNotify ?? false,
      payload: threadKey,
      threadKey: threadKey,
      showPreviewOverride: showPreview,
      channel: MessageNotificationChannel.chat,
      isCurrent: isCurrent,
    );
  }

  Future<void> _replaceConnectedSession({
    required XmppConnection nextConnection,
    required mox.JID jid,
    required String password,
  }) async {
    _setConnection(nextConnection);
    _configureSocketCallbacks();
    await _attachOmemoActivityStream(jid);
    _myJid = jid;
    await _initConnection(preHashed: _connectionPasswordPreHashed);
    await _attachXmppEventStream();
    _connection.connectionSettings = XmppConnectionSettings(
      jid: jid,
      password: password,
    );

    _connectInFlight = true;
    late final moxlib.Result<bool, mox.XmppError> result;
    try {
      result = await _connection.connect(
        shouldReconnect: false,
        waitForConnection: true,
        waitUntilLogin: true,
      );
    } finally {
      _connectInFlight = false;
    }
    if (result.isType<mox.XmppError>()) {
      final error = result.get<mox.XmppError>();
      if (_isAuthenticationError(error)) {
        await _stopSessionAfterNonRecoverableError(
          authenticationFailureJid: jid.toBare().toString(),
        );
        throw XmppAuthenticationException(error is Exception ? error : null);
      }
      throw XmppNetworkException(error is Exception ? error : null);
    }
    if (!result.get<bool>()) {
      await _stopSessionAfterNonRecoverableError(
        authenticationFailureJid: jid.toBare().toString(),
      );
      throw XmppAuthenticationException();
    }

    await _connection.setShouldReconnect(true);
    await _attachMessageNotificationSubscription();
    _markForegroundServiceActiveForSocketIfNeeded();
  }

  Future<String?> _notificationBodyForMessage(Message message) async {
    final text = ChatSubjectCodec.previewText(
      body: message.body,
      subject: message.subject,
    );
    if (text != null) {
      return text;
    }
    final attachment = await _notificationAttachmentForMessage(message);
    if (!attachment.hasAttachment) {
      return null;
    }
    return _notificationAttachmentLabel(attachment.metadata);
  }

  Future<({bool hasAttachment, FileMetadataData? metadata})>
  _notificationAttachmentForMessage(Message message) async {
    final messageId = message.stanzaID.trim();
    final metadataId = message.fileMetadataID?.trim();
    if (messageId.isEmpty && (metadataId == null || metadataId.isEmpty)) {
      return (hasAttachment: false, metadata: null);
    }
    return _dbOpReturning<
      XmppDatabase,
      ({bool hasAttachment, FileMetadataData? metadata})
    >((db) async {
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
          if (attachments.isEmpty) {
            return (hasAttachment: true, metadata: null);
          }
          final ordered = attachments.toList(growable: false)
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
          return (
            hasAttachment: true,
            metadata: await db.getFileMetadata(ordered.first.fileMetadataId),
          );
        }
      }
      if (metadataId == null || metadataId.isEmpty) {
        return (hasAttachment: false, metadata: null);
      }
      return (
        hasAttachment: true,
        metadata: await db.getFileMetadata(metadataId),
      );
    });
  }

  String _notificationAttachmentLabel(FileMetadataData? metadata) {
    final filename = metadata?.filename.trim();
    if (filename == null || filename.isEmpty) {
      return localizations.notificationAttachmentLabel;
    }
    return localizations.notificationAttachmentLabelWithName(filename);
  }

  String _notificationConversationTitle({
    required Chat? chat,
    required Message message,
  }) {
    final displayName = chat?.localizedDisplayName(localizations).trim();
    if (displayName?.isNotEmpty == true) {
      return displayName!;
    }
    return _notificationAddressLabel(message.chatId);
  }

  String _notificationSenderName({
    required Chat? chat,
    required Message message,
  }) {
    if (chat?.type == ChatType.groupChat) {
      final nick = _nickFromSender(message.senderJid)?.trim();
      if (nick?.isNotEmpty == true) {
        return nick!;
      }
    }
    if (chat?.type == ChatType.chat) {
      final displayName = chat?.localizedDisplayName(localizations).trim();
      if (displayName?.isNotEmpty == true) {
        return displayName!;
      }
    }
    return _notificationAddressLabel(message.senderJid);
  }

  String _notificationAddressLabel(String address) {
    final label = addressDisplayLabel(address)?.trim();
    if (label?.isNotEmpty == true) {
      return label!;
    }
    final safeAddress = address.displaySafeJid?.trim();
    if (safeAddress?.isNotEmpty == true) {
      return safeAddress!;
    }
    return address.trim();
  }

  String? _nickFromSender(String senderJid) {
    return addressResourcePart(senderJid);
  }

  bool _isAuthenticationError(mox.XmppError error) {
    if (error is mox.NegotiatorReturnedError) {
      return _isAuthenticationError(error.error);
    }
    if (error is _NonRecoverableSaslError) {
      return _isAuthenticationError(error.inner);
    }
    if (error is mox.SaslError) {
      return error is mox.SaslNotAuthorizedError ||
          error is mox.SaslCredentialsExpiredError ||
          error is mox.SaslAccountDisabledError;
    }
    if (error is mox.InvalidHandshakeCredentialsError) {
      return true;
    }
    return false;
  }

  Future<void> _initConnection({
    bool preHashed = false,
    bool forceFreshAuthentication = false,
  }) async {
    final epoch = _lifecycleEpoch;
    final connection = _connection;
    _xmppLogger.info('Initializing connection object...');
    if (forceFreshAuthentication) {
      await _dbOp<XmppStateStore>((ss) async {
        await ss.delete(key: resourceStorageKey);
        await ss.delete(key: fastTokenStorageKey);
      }, awaitDatabase: true);
      _ensureConnectionEpoch(epoch);
    }
    final String? storedResource = forceFreshAuthentication
        ? null
        : await _dbOpReturning<XmppStateStore, String?>(
            (ss) async => ss.read(key: resourceStorageKey) as String?,
          );
    _ensureConnectionEpoch(epoch);
    final storedMucServiceHost = await _dbOpReturning<XmppStateStore, String?>(
      (ss) async => ss.read(key: _mucServiceHostStorageKey) as String?,
    );
    _ensureConnectionEpoch(epoch);
    _restoreMucServiceHost(storedMucServiceHost);
    final smNegotiator = mox.StreamManagementNegotiator();
    if (storedResource != null && storedResource.isNotEmpty) {
      smNegotiator.resource = storedResource;
    }
    final featureNegotiators = <mox.XmppFeatureNegotiatorBase>[
      XmppTlsRequirementNegotiator(),
      XmppStartTlsNegotiator(),
      mox.CSINegotiator(),
      mox.RosterFeatureNegotiator(),
      mox.PresenceNegotiator(),
      SaslScramNegotiator(preHashed: preHashed),
      mox.CarbonsNegotiator(),
      if (_enableStreamManagement) smNegotiator,
      AxiSasl2Negotiator(),
      mox.Bind2Negotiator()..tag = 'axichat',
      mox.FASTSaslNegotiator(),
    ];
    await connection.registerFeatureNegotiators(featureNegotiators);
    _ensureConnectionEpoch(epoch);

    _prepareLegacyOmemoManager();
    if (isDatabaseReady) {
      await _initializePrincipalLegacyOmemo();
      _ensureConnectionEpoch(epoch);
    }
    await connection.registerManagers(featureManagers);
    _ensureConnectionEpoch(epoch);
    connection.getManager<mox.MessageManager>()?.registerMessageSendingCallback(
      messageDeliveryReceiptRequestSendingCallback,
    );
    await _prepareMucRoomsFromStateStore();
    _ensureConnectionEpoch(epoch);

    if (_enableStreamManagement) {
      final sm = connection.getManager<XmppStreamManagementManager>();
      if (sm != null) {
        if (forceFreshAuthentication) {
          await sm.resetState();
          _ensureConnectionEpoch(epoch);
          await sm.clearPersistedState();
          _ensureConnectionEpoch(epoch);
        } else if (await sm.hasPersistedState()) {
          _ensureConnectionEpoch(epoch);
          await connection.loadStreamState();
        }
      }
    }
    _ensureConnectionEpoch(epoch);
    await _dbOp<XmppStateStore>((ss) async {
      final String? fastToken = forceFreshAuthentication
          ? null
          : ss.read(key: fastTokenStorageKey) as String?;
      var userAgentId = ss.read(key: userAgentStorageKey) as String?;
      if (userAgentId == null) {
        userAgentId = uuid.v4();
        await ss.write(key: userAgentStorageKey, value: userAgentId);
      }
      _ensureConnectionEpoch(epoch);
      connection
        ..setFastToken(fastToken)
        ..setUserAgent(
          mox.UserAgent(software: appDisplayName, id: userAgentId),
        );
    });
    _ensureConnectionEpoch(epoch);
  }

  Future<XmppDatabase> _buildDatabase(String prefix, String passphrase) async {
    final principalAccountJid = _myJid?.toBare().toString();
    if (principalAccountJid == null) {
      throw StateError('Cannot open XMPP storage before account selection.');
    }
    if (kEnableDemoChats) {
      final useSqlCipher = Platform.isAndroid;
      if (!useSqlCipher) {
        return XmppDrift.inMemory(principalAccountJid: principalAccountJid);
      }
      return _databaseFactory(prefix, passphrase, principalAccountJid);
    }
    return _databaseFactory(prefix, passphrase, principalAccountJid);
  }

  Future<void> _initDatabases(
    String prefix,
    String passphrase, {
    required int epoch,
  }) async {
    await deferToError(
      defer: (error) async {
        if (epoch == _lifecycleEpoch) await _reset(error);
      },
      operation: () async {
        try {
          _ensureConnectionEpoch(epoch);
          _xmppLogger.info('Opening databases...');
          if (!_stateStore.isCompleted) {
            final store = await _stateStoreFactory(prefix, passphrase);
            if (epoch != _lifecycleEpoch) {
              await store.close();
              throw XmppAbortedException();
            }
            _stateStore.complete(store);
          }
          if (!_database.isCompleted) {
            final database = await _buildDatabase(prefix, passphrase);
            if (epoch != _lifecycleEpoch) {
              await database.close();
              throw XmppAbortedException();
            }
            _database.complete(database);
          }
          await initializeMessageRequests();
          _notifyDatabaseReloaded();
          await _initializeAvatarEncryption(passphrase);
          _ensureConnectionEpoch(epoch);
        } on XmppAbortedException {
          rethrow;
        } on Exception catch (e) {
          _xmppLogger.severe('Failed to create databases:', e);
          throw XmppDatabaseCreationException(e);
        }
      },
    );
    _ensureConnectionEpoch(epoch);
    await _seedDemoChatsIfNeeded();
  }

  Future<void> _seedDemoChatsIfNeeded() async {
    if (_demoSeedAttempted || !kEnableDemoChats) return;
    _demoSeedAttempted = true;
    if (_myJid == null) {
      try {
        _myJid = mox.JID.fromString(kDemoSelfJid);
      } on Exception catch (error, stackTrace) {
        _xmppLogger.fine('Failed to apply demo JID', error, stackTrace);
      }
    }
    try {
      final scripts = DemoChats.scripts();
      await _dbOp<XmppDatabase>((db) async {
        for (final script in scripts) {
          final existingChat = await db.getChat(script.chat.chatId);
          if (existingChat != null) {
            var updated = existingChat;
            var changes = const ChatsCompanion();
            if (existingChat.chatId == 'eliot@gmail.com') {
              updated = updated.copyWith(
                title: script.chat.title,
                contactDisplayName: script.chat.contactDisplayName,
                emailAddress: script.chat.emailAddress,
              );
              changes = changes.copyWith(
                title: Value(script.chat.title),
                contactDisplayName: Value(script.chat.contactDisplayName),
                emailAddress: Value(script.chat.emailAddress),
              );
            }
            if (script.chat.defaultTransport.isEmail &&
                !updated.defaultTransport.isEmail) {
              updated = updated.copyWith(
                transport: MessageTransport.email,
                emailAddress: script.chat.emailAddress,
              );
              changes = changes.copyWith(
                transport: const Value(MessageTransport.email),
                emailAddress: Value(script.chat.emailAddress),
              );
            }
            final latestSeededMessage = await _seedDemoMessagesForChat(
              db: db,
              script: script,
            );
            final latestSeededTimestamp = latestSeededMessage?.timestamp;
            if (latestSeededTimestamp != null &&
                updated.lastChangeTimestamp.isBefore(latestSeededTimestamp)) {
              updated = updated.copyWith(
                lastChangeTimestamp: latestSeededTimestamp,
              );
              changes = changes.copyWith(
                lastChangeTimestamp: Value(latestSeededTimestamp),
              );
            }
            if (updated != existingChat) {
              await db.updateChat(
                chatId: existingChat.chatId,
                changes: changes,
              );
            }
            continue;
          }
          await _seedDemoChat(db: db, script: script);
        }
      }, awaitDatabase: true);
      _seedDemoRoomOccupants(scripts);
      await _seedDemoReactions(scripts);
      await _seedDemoAvatars(scripts);
      await _seedDemoAttachmentMessages(scripts);
      await _seedDemoPinnedMessages(scripts);
    } on Exception catch (error, stackTrace) {
      _xmppLogger.fine('Skipping demo chat seed', error, stackTrace);
    }
  }

  Future<void> _seedDemoChat({
    required XmppDatabase db,
    required DemoChatScript script,
  }) async {
    final chat = script.chat;
    await db.createChat(chat);
    for (final attachment in script.attachments) {
      final seeded = await _seedDemoAttachment(attachment);
      if (seeded != null) {
        await db.saveFileMetadata(seeded);
      }
    }
    final latestMessage = await _seedDemoMessagesForChat(
      db: db,
      script: script,
    );
    if (latestMessage != null) {
      await db.updateChat(
        chatId: chat.chatId,
        changes: ChatsCompanion(
          unreadCount: const Value(0),
          lastChangeTimestamp: latestMessage.timestamp == null
              ? const Value.absent()
              : Value(latestMessage.timestamp!),
        ),
      );
    }
    final roomState = script.roomState;
    if (chat.type == ChatType.groupChat && roomState != null) {
      for (final occupant in roomState.occupants.values) {
        updateOccupantFromPresence(
          roomJid: chat.chatId,
          occupantId: occupant.occupantId,
          nick: occupant.nick,
          realJid: occupant.realJid,
          affiliation: occupant.affiliation,
          role: occupant.role,
          isPresent: occupant.isPresent,
        );
      }
    }
  }

  Future<Message?> _seedDemoMessagesForChat({
    required XmppDatabase db,
    required DemoChatScript script,
  }) async {
    final messages = script.messages;
    if (messages.isEmpty) {
      return null;
    }
    Message latest = messages.first;
    for (final message in messages) {
      final existing = await db.getMessageByStanzaID(
        message.stanzaID,
        chatId: message.chatId,
      );
      if (existing == null) {
        await db.saveMessage(message, chatType: script.chat.type);
      } else {
        if (existing != message) {
          await db.updateMessage(message);
        }
      }
      final latestTimestamp = latest.timestamp;
      final messageTimestamp = message.timestamp;
      if (latestTimestamp == null) {
        latest = message;
        continue;
      }
      if (messageTimestamp == null) {
        continue;
      }
      if (messageTimestamp.isAfter(latestTimestamp)) {
        latest = message;
      }
    }
    return latest;
  }

  Future<FileMetadataData?> _seedDemoAttachment(
    DemoAttachmentAsset attachment,
  ) async {
    final materialized = await materializeDemoAsset(
      assetPath: attachment.assetPath,
      fileName: attachment.fileName,
    );
    if (materialized == null) return null;
    return FileMetadataData(
      id: attachment.id,
      filename: attachment.fileName,
      path: materialized.path,
      mimeType: attachment.mimeType,
      sizeBytes: materialized.sizeBytes,
      width: materialized.width,
      height: materialized.height,
    );
  }

  void _seedDemoRoomOccupants(List<DemoChatScript> scripts) {
    if (!_demoOfflineMode) return;
    for (final script in scripts) {
      final chat = script.chat;
      if (chat.type != ChatType.groupChat) continue;
      final roomState = script.roomState;
      if (roomState == null) continue;
      for (final occupant in roomState.occupants.values) {
        updateOccupantFromPresence(
          roomJid: chat.chatId,
          occupantId: occupant.occupantId,
          nick: occupant.nick,
          realJid: occupant.realJid,
          affiliation: occupant.affiliation,
          role: occupant.role,
          isPresent: occupant.isPresent,
        );
      }
    }
  }

  static const _demoReactionThumbsUp = '👍';
  static const _demoReactionFire = '🔥';
  static const _demoReactionHeart = '❤️';
  static const _demoReactionLaugh = '😂';
  static const _demoReactionMind = '🧠';
  static const _demoReactionClap = '👏';

  static const _demoFranklinReactionSets = <List<String>>[
    <String>[_demoReactionThumbsUp],
    <String>[_demoReactionFire],
    <String>[_demoReactionLaugh],
    <String>[_demoReactionFire],
    <String>[_demoReactionThumbsUp, _demoReactionHeart],
    <String>[_demoReactionLaugh, _demoReactionFire],
  ];

  static const _demoFounderBareJids = <String>[
    kDemoSelfJid,
    'george@axi.im',
    'thomas@axi.im',
    'john@axi.im',
    'james@axi.im',
    'alex@axi.im',
  ];

  Future<void> _seedDemoReactions(List<DemoChatScript> scripts) async {
    if (!_demoOfflineMode) return;
    await _dbOp<XmppDatabase>((db) async {
      final updatedAt = DateTime.timestamp().toUtc();
      for (final script in scripts) {
        final chat = script.chat;
        final messages = script.messages;

        if (chat.defaultTransport.isEmail) {
          for (final message in messages) {
            await db.replaceReactions(
              messageId: message.stanzaID,
              senderJid: kDemoSelfJid,
              emojis: const [],
              updatedAt: updatedAt,
              identityVerified: true,
              chatId: message.chatId,
            );
            await db.replaceReactions(
              messageId: message.stanzaID,
              senderJid: chat.chatId,
              emojis: const [],
              updatedAt: updatedAt,
              identityVerified: true,
              chatId: message.chatId,
            );
          }
          continue;
        }

        if (messages.length < 2) continue;

        final existingReactions = await db.getReactionsForChat(chat.chatId);
        bool hasReactionsForMessage(String messageId) {
          for (final reaction in existingReactions) {
            if (reaction.messageID == messageId) return true;
          }
          return false;
        }

        if (chat.type == ChatType.groupChat) {
          final franklinMessage = messages
              .where(
                (message) =>
                    (_nickFromSender(message.senderJid) ?? '').toLowerCase() ==
                    'ben',
              )
              .firstOrNull;
          if (franklinMessage != null &&
              !hasReactionsForMessage(franklinMessage.stanzaID)) {
            const reactors = _demoFounderBareJids;
            final reactionCount = math.min(reactors.length, 2);
            for (var i = 0; i < reactionCount; i += 1) {
              await db.replaceReactions(
                messageId: franklinMessage.stanzaID,
                senderJid: reactors[i],
                emojis: _demoFranklinReactionSets[i],
                updatedAt: updatedAt,
                identityVerified: true,
                chatId: franklinMessage.chatId,
              );
            }
          }

          final groupBannerMessage = messages
              .where((message) => message.stanzaID == 'demo-group-banner-1')
              .firstOrNull;
          if (groupBannerMessage != null &&
              !hasReactionsForMessage(groupBannerMessage.stanzaID)) {
            await db.replaceReactions(
              messageId: groupBannerMessage.stanzaID,
              senderJid: kDemoSelfJid,
              emojis: const [_demoReactionThumbsUp, _demoReactionHeart],
              updatedAt: updatedAt,
              identityVerified: true,
              chatId: groupBannerMessage.chatId,
            );
          }

          final madisonMessages = messages.where(
            (message) =>
                (_nickFromSender(message.senderJid) ?? '').toLowerCase() ==
                'james',
          );
          final madisonSecondMessage = madisonMessages.length >= 2
              ? madisonMessages.elementAt(1)
              : null;
          if (madisonSecondMessage != null &&
              !hasReactionsForMessage(madisonSecondMessage.stanzaID)) {
            await db.replaceReactions(
              messageId: madisonSecondMessage.stanzaID,
              senderJid: kDemoSelfJid,
              emojis: const [_demoReactionThumbsUp, _demoReactionMind],
              updatedAt: updatedAt,
              identityVerified: true,
              chatId: madisonSecondMessage.chatId,
            );
            await db.replaceReactions(
              messageId: madisonSecondMessage.stanzaID,
              senderJid: 'george@axi.im',
              emojis: const [_demoReactionClap],
              updatedAt: updatedAt,
              identityVerified: true,
              chatId: madisonSecondMessage.chatId,
            );
          }
          continue;
        }

        final targetMessage = messages[messages.length - 2];
        if (hasReactionsForMessage(targetMessage.stanzaID)) continue;

        final senderBare = _safeBareJid(targetMessage.senderJid);
        final reactor = senderBare == kDemoSelfJid ? chat.chatId : kDemoSelfJid;
        await db.replaceReactions(
          messageId: targetMessage.stanzaID,
          senderJid: reactor,
          emojis: const [_demoReactionThumbsUp],
          updatedAt: updatedAt,
          identityVerified: true,
          chatId: targetMessage.chatId,
        );
      }
    }, awaitDatabase: true);
  }

  Future<void> _seedDemoAvatars(List<DemoChatScript> scripts) async {
    if (!_demoOfflineMode) return;
    if (avatarEncryptionKey == null) {
      _xmppLogger.fine(
        'Skipping demo avatar seed; encryption key unavailable.',
      );
      return;
    }
    final avatarAssets = DemoChats.avatarAssets();
    if (avatarAssets.isEmpty) return;
    for (final script in scripts) {
      final avatar = avatarAssets[script.chat.chatId];
      if (avatar == null) continue;
      await _seedDemoAvatarForJid(jid: script.chat.chatId, avatar: avatar);
    }
    final selfAvatar = avatarAssets[kDemoSelfJid];
    if (selfAvatar != null) {
      await _seedDemoAvatarForJid(jid: kDemoSelfJid, avatar: selfAvatar);
    }
  }

  static const ui.Color _demoWashingtonBackground = ui.Color(0xFF0A84FF);
  static const ui.Color _demoJeffersonBackground = ui.Color(0xFFFFD60A);
  static const ui.Color _demoAdamsBackground = ui.Color(0xFFFF3B30);
  static const ui.Color _demoMadisonBackground = ui.Color(0xFF34C759);
  static const ui.Color _demoHamiltonBackground = ui.Color(0xFFAF52DE);
  static const ui.Color _demoFranklinBackground = ui.Color(0xFFFFFFFF);

  Future<({String path, int sizeBytes, int? width, int? height})?>
  materializeDemoAsset({
    required String assetPath,
    required String fileName,
  }) async {
    if (!kEnableDemoChats) return null;
    final operationEpoch = lifecycleEpoch;
    try {
      final prefix = activeDatabasePrefix;
      if (prefix == null) throw XmppAbortedException();
      final demoDir = await appOwnedAttachmentStorageDirectory(
        prefix,
        childDirectoryName: 'demo_attachments',
      );
      if (operationEpoch != lifecycleEpoch) throw XmppAbortedException();
      final filePath = p.join(demoDir.path, fileName);
      final file = File(filePath);
      Uint8List data;
      if (await file.exists()) {
        data = await file.readAsBytes();
      } else {
        final bytes = await rootBundle.load(assetPath);
        data = bytes.buffer.asUint8List();
        if (operationEpoch != lifecycleEpoch) throw XmppAbortedException();
        await file.writeAsBytes(data, flush: true);
      }
      if (data.isEmpty) return null;
      img.Image? decoded;
      try {
        decoded = img.decodeImage(data);
      } on Exception catch (_) {
        decoded = null;
      }
      if (operationEpoch != lifecycleEpoch) throw XmppAbortedException();
      return (
        path: filePath,
        sizeBytes: data.length,
        width: decoded?.width,
        height: decoded?.height,
      );
    } on Exception catch (error, stackTrace) {
      _xmppLogger.fine(
        'Failed to materialize demo asset $assetPath',
        error,
        stackTrace,
      );
      return null;
    }
  }

  Future<void> _seedDemoAttachmentMessages(List<DemoChatScript> scripts) async {
    if (!kEnableDemoChats) return;
    await _dbOp<XmppDatabase>((db) async {
      for (final script in scripts) {
        if (script.attachments.isEmpty) continue;
        for (final attachment in script.attachments) {
          FileMetadataData? metadata = await db.getFileMetadata(attachment.id);
          final path = metadata?.path;
          if (metadata == null || path == null || !await File(path).exists()) {
            metadata = await _seedDemoAttachment(attachment);
          }
          if (metadata != null) {
            await db.saveFileMetadata(metadata);
          }
          final messageWithAttachment = script.messages
              .where((message) => message.fileMetadataID == attachment.id)
              .firstOrNull;
          if (messageWithAttachment == null) continue;
          final existing = await db.getMessageByStanzaID(
            messageWithAttachment.stanzaID,
            chatId: messageWithAttachment.chatId,
          );
          if (existing != null) continue;
          await db.saveMessage(
            messageWithAttachment,
            chatType: script.chat.type,
          );
        }
      }
    }, awaitDatabase: true);
  }

  Future<void> _seedDemoPinnedMessages(List<DemoChatScript> scripts) async {
    if (!kEnableDemoChats) return;
    final seedPinnedAtBase = demoNow().toUtc();
    await _dbOp<XmppDatabase>((db) async {
      for (final script in scripts) {
        final pinnedIds = script.pinnedMessageStanzaIds;
        if (pinnedIds.isEmpty) {
          continue;
        }
        final existingEntries = await db.getPinnedMessages(script.chat.chatId);
        final existingIds = existingEntries
            .map((entry) => entry.messageStanzaId)
            .toSet();
        final seededMessageIds = script.messages
            .map((message) => message.stanzaID)
            .toSet();
        for (var index = 0; index < pinnedIds.length; index += 1) {
          final stanzaId = pinnedIds[index].trim();
          if (stanzaId.isEmpty ||
              existingIds.contains(stanzaId) ||
              !seededMessageIds.contains(stanzaId)) {
            continue;
          }
          await db.upsertPinnedMessage(
            PinnedMessageEntry(
              messageStanzaId: stanzaId,
              chatId: script.chat.chatId,
              pinnedAt: seedPinnedAtBase.subtract(Duration(seconds: index)),
              active: true,
            ),
          );
          existingIds.add(stanzaId);
        }
      }
    }, awaitDatabase: true);
  }

  ui.Color? _demoAvatarBackgroundForJid(String jid) {
    final normalized = normalizedAddressValue(jid);
    if (normalized == null) {
      return null;
    }
    return switch (normalized) {
      kDemoSelfJid => _demoFranklinBackground,
      'george@axi.im' => _demoWashingtonBackground,
      'thomas@axi.im' => _demoJeffersonBackground,
      'john@axi.im' => _demoAdamsBackground,
      'james@axi.im' => _demoMadisonBackground,
      'alex@axi.im' => _demoHamiltonBackground,
      _ => null,
    };
  }

  Future<Uint8List> _applyDemoAvatarBackground({
    required Uint8List bytes,
    required ui.Color background,
  }) async {
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return bytes;
      final canvas = img.Image(
        width: decoded.width,
        height: decoded.height,
        numChannels: 4,
        format: img.Format.uint8,
      );
      img.fill(canvas, color: _imgColor(background.toARGB32()));
      img.compositeImage(canvas, decoded);
      final output = Uint8List.fromList(img.encodePng(canvas, level: 4));
      if (output.isEmpty) return bytes;
      return output;
    } on Exception {
      return bytes;
    }
  }

  img.Color _imgColor(int argb) => img.ColorUint8.rgba(
    (argb >> 16) & 0xFF,
    (argb >> 8) & 0xFF,
    argb & 0xFF,
    (argb >> 24) & 0xFF,
  );

  Future<void> _seedDemoAvatarForJid({
    required String jid,
    required DemoContactAvatar avatar,
  }) async {
    try {
      final data = await rootBundle.load(avatar.assetPath);
      if (data.lengthInBytes == 0) return;
      final background = _demoAvatarBackgroundForJid(jid);
      final raw = data.buffer.asUint8List();
      final bytes = background == null
          ? raw
          : await _applyDemoAvatarBackground(
              bytes: raw,
              background: background,
            );
      final avatarPath = await _writeAvatarFile(bytes: bytes);
      await _storeAvatar(jid: jid, path: avatarPath, hash: avatar.hash);
    } catch (error, stackTrace) {
      _xmppLogger.fine(
        'Failed to seed demo avatar from ${avatar.assetPath}',
        error,
        stackTrace,
      );
    }
  }

  @override
  Future<void> disconnect() async {
    _xmppLogger.info('Logging out...');
    await _reset();
    _xmppLogger.info('Logged out.');
  }

  Future<void> suspendBackgroundRuntime() async {
    if (!_hasInitializedConnection) return;
    await pauseAutomaticReconnect();
    await _connection.disconnect();
    if (_connection.socketWrapper case final ForegroundSocketWrapper wrapper) {
      await wrapper.reset();
    }
  }

  @override
  Future<void> pauseAutomaticReconnect() async {
    if (!hasConnectionSettings) {
      return;
    }
    _automaticReconnectPaused = true;
    _pingController.stop();
    await _stopNetworkAvailabilityListener();
    _cancelConnectingWatchdog();
    if (connectionState == ConnectionState.connected ||
        connectionState == ConnectionState.connecting) {
      _setConnectionState(ConnectionState.notConnected);
    }
    await _connection.setShouldReconnect(false);
  }

  @override
  Future<void> cleanupUnregisterLocalData({
    required String jid,
    String? databasePrefix,
  }) async {
    XmppDatabase? liveDatabase;
    var cleanupPrefix = _validatedUnregisterCleanupPrefix(databasePrefix);
    if (databasesInitialized && sameNormalizedAddressValue(myJid, jid)) {
      try {
        liveDatabase = await database;
      } on Exception catch (error, stackTrace) {
        _xmppLogger.warning(
          'Failed to capture XMPP database for unregister cleanup',
          error,
          stackTrace,
        );
      }
    }
    if (liveDatabase != null) {
      try {
        await liveDatabase.deleteFile();
      } on FileSystemException catch (error, stackTrace) {
        _xmppLogger.warning(
          'Failed to delete XMPP database during unregister cleanup',
          error,
          stackTrace,
        );
      }
    }

    if (cleanupPrefix == null) {
      return;
    }
    if (liveDatabase == null) {
      try {
        await _deleteUnregisterDatabaseArtifacts(cleanupPrefix);
      } on Exception catch (error, stackTrace) {
        _xmppLogger.warning(
          'Failed to delete XMPP database during unregister cleanup',
          error,
          stackTrace,
        );
      }
      try {
        await _deleteUnregisterAttachmentDirectory(cleanupPrefix);
      } on Exception catch (error, stackTrace) {
        _xmppLogger.warning(
          'Failed to delete XMPP attachment directory during unregister cleanup',
          error,
          stackTrace,
        );
      }
    }
    await _deleteUnregisterStateStoreDirectory(cleanupPrefix);
  }

  String? _validatedUnregisterCleanupPrefix(String? databasePrefix) {
    final trimmed = databasePrefix?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    final normalized = tryNormalizeAppOwnedPathSegment(trimmed);
    if (normalized == null) {
      _xmppLogger.warning(
        'Ignoring invalid database prefix during unregister cleanup.',
      );
    }
    return normalized;
  }

  Future<void> clearSessionTokens() async {
    _reconnectBlocked = true;
    _sessionReconnectEnabled = false;
    _pingController.stop();
    _cancelConnectingWatchdog();
    _invalidateBootstrapOperations();
    await _connection.setShouldReconnect(false);
    await _stopNetworkAvailabilityListener();
    if (_hasInitializedConnection) {
      final sm = _connection.getManager<XmppStreamManagementManager>();
      await sm?.resetState();
      await sm?.clearPersistedState();
    }
    await _dbOp<XmppStateStore>(
      (ss) => ss.delete(key: fastTokenStorageKey),
      awaitDatabase: true,
    );
  }

  Future<void> _deleteUnregisterDatabaseArtifacts(String prefix) async {
    const databaseWalSuffix = '-wal';
    const databaseShmSuffix = '-shm';
    const databaseJournalSuffix = '-journal';
    final expectedDatabaseFile = await dbFileFor(prefix);
    final basePath = expectedDatabaseFile.path;
    final candidates = <File>[
      File(basePath),
      File('$basePath$databaseWalSuffix'),
      File('$basePath$databaseShmSuffix'),
      File('$basePath$databaseJournalSuffix'),
    ];
    for (final candidate in candidates) {
      try {
        final deleted = await deleteAppOwnedFile(
          file: candidate,
          expectedPath: candidate.path,
        );
        if (!deleted) {
          _xmppLogger.warning(
            'Skipped database artifact cleanup for unexpected path ${candidate.path}',
          );
        }
      } on FileSystemException catch (error, stackTrace) {
        _xmppLogger.warning(
          'Failed to delete database artifact ${candidate.path}',
          error,
          stackTrace,
        );
      }
    }
  }

  Future<void> _deleteUnregisterAttachmentDirectory(String prefix) async {
    final attachmentRoot = await appOwnedAttachmentRootDirectory();
    final directory = Directory(
      p.join(attachmentRoot.path, normalizeAttachmentStoragePrefix(prefix)),
    );
    try {
      final deleted = await deleteAppOwnedDirectoryTree(
        directory: directory,
        expectedPath: directory.path,
      );
      if (!deleted) {
        _xmppLogger.warning(
          'Skipped attachment cleanup for unexpected path ${directory.path}',
        );
      }
    } on FileSystemException catch (error, stackTrace) {
      _xmppLogger.warning(
        'Failed to delete attachment directory ${directory.path}',
        error,
        stackTrace,
      );
    }
  }

  Future<void> _deleteUnregisterStateStoreDirectory(String prefix) async {
    final rootDirectory = await prepareAppStorageDirectory();
    final directory = Directory(p.join(rootDirectory.path, prefix));
    try {
      final deleted = await deleteAppOwnedDirectoryTree(
        directory: directory,
        expectedPath: directory.path,
      );
      if (!deleted) {
        _xmppLogger.warning(
          'Skipped XMPP state store cleanup for unexpected path ${directory.path}',
        );
      }
    } on FileSystemException catch (error, stackTrace) {
      _xmppLogger.warning(
        'Failed to delete XMPP state store directory ${directory.path}',
        error,
        stackTrace,
      );
    }
  }

  void _configureSocketCallbacks() {
    final connection = _connection;
    connection.socketWrapper.registerConnectionCallbacks(
      onConnectSuccess: () {
        if (!identical(_connection, connection)) {
          return;
        }
        _resetConnectTimeoutTracking();
      },
      onConnectError: (error) {
        if (!identical(_connection, connection)) {
          return;
        }
        _handleSocketConnectError(error);
      },
      onConnectFailure: () async {
        if (!identical(_connection, connection)) {
          return;
        }
        await _handleSocketConnectFailure(connection);
      },
    );
  }

  void _ensureNetworkAvailabilityListener() {
    if (_networkAvailabilitySubscription != null) {
      return;
    }
    final networkAvailabilityService = NetworkAvailabilityService.instance;
    void handleAvailability(NetworkAvailability availability) {
      _xmppLogger.info(
        'Network availability event received: availability=$availability '
        'connectionState=$connectionState',
      );
      if (!availability.isAvailable) {
        return;
      }
      fireAndForget(
        () => requestReconnect(ReconnectTrigger.networkAvailable),
        operationName: 'XmppService.reconnectOnNetworkAvailable',
      );
    }

    _networkAvailabilitySubscription = networkAvailabilityService.stream.listen(
      handleAvailability,
    );
    fireAndForget(
      networkAvailabilityService.start,
      operationName: 'XmppService.startNetworkAvailabilityListener',
    );
  }

  Future<void> _stopNetworkAvailabilityListener() async {
    final subscription = _networkAvailabilitySubscription;
    if (subscription == null) return;
    _networkAvailabilitySubscription = null;
    await subscription.cancel();
    await NetworkAvailabilityService.instance.stop();
  }

  void _resetConnectTimeoutTracking() {
    _consecutiveConnectTimeouts = 0;
  }

  void _handleSocketConnectError(SocketException error) {
    if (!_sessionReconnectEnabled) {
      return;
    }
    if (!_isTimeoutSocketError(error)) {
      _consecutiveConnectTimeouts = 0;
      return;
    }
    _consecutiveConnectTimeouts += 1;
    if (_consecutiveConnectTimeouts < _staleConnectionTimeoutThreshold) {
      return;
    }
    final timeoutCount = _consecutiveConnectTimeouts;
    _consecutiveConnectTimeouts = 0;
    _xmppLogger.warning(
      'Stale connection detected after $timeoutCount consecutive timeouts.',
    );
    if (!connected) {
      _setConnectionState(ConnectionState.notConnected);
    }
  }

  Future<void> _handleSocketConnectFailure(XmppConnection connection) async {
    final policy = connection.reconnectionPolicy;
    final activity = policy.reconnectActivity;
    if (activity == XmppReconnectActivity.awaitingNegotiation) {
      return;
    }
    if (activity == XmppReconnectActivity.dispatching ||
        activity == XmppReconnectActivity.awaitingSocket) {
      await policy.onFailure();
    }
    if (!identical(_connection, connection)) {
      return;
    }
    if (connectionState == ConnectionState.connecting) {
      _setConnectionState(ConnectionState.notConnected);
    }
  }

  bool _isTimeoutSocketError(SocketException error) {
    final code = error.osError?.errorCode;
    if (code != null && _timeoutErrorCodes.contains(code)) {
      return true;
    }
    return error.message.toLowerCase().contains('timed out');
  }

  Future<void> setClientState([bool active = true]) => _setClientState(active);

  Future<void> _setClientState(bool active, {bool force = false}) async {
    if (!connected) return;

    if (_connection.getManager<mox.CSIManager>() case final csi?) {
      if (active && (force || !csi.isActive)) {
        _xmppLogger.info('Setting CSI to active...');
        await csi.setActive();
      } else if (!active && (force || csi.isActive)) {
        _xmppLogger.info('Setting CSI to inactive...');
        await csi.setInactive();
      }
    }
    if (active && _automaticReconnectPaused) {
      if (!await _restoreAutomaticReconnectAfterPause()) {
        _xmppLogger.info(
          'Failed to restore automatic reconnect after foreground client state.',
        );
      }
    }
  }

  Future<bool> _restoreAutomaticReconnectAfterPause() async {
    if (!_automaticReconnectPaused) {
      return true;
    }
    if (_sessionReconnectEnabled &&
        _connection.hasConnectionSettings &&
        !await _enableReconnectIfNeeded()) {
      return false;
    }
    _automaticReconnectPaused = false;
    _ensureNetworkAvailabilityListener();
    _pingController.setConnected(connectionState == ConnectionState.connected);
    return true;
  }

  bool get _clientLifecycleActive {
    final lifecycleState = _lifecycleStateProvider();
    return lifecycleState == AppLifecycleState.resumed ||
        lifecycleState == AppLifecycleState.inactive;
  }

  Future<bool> _enableReconnectIfNeeded() async {
    if (_reconnectBlocked || !_synchronousConnection.isCompleted) {
      return false;
    }
    final bool shouldReconnect = await _connection.reconnectionPolicy
        .getShouldReconnect();
    if (_reconnectBlocked || !_synchronousConnection.isCompleted) {
      return false;
    }
    if (shouldReconnect) {
      return true;
    }
    try {
      await _connection.setShouldReconnect(true);
      if (_reconnectBlocked || !_synchronousConnection.isCompleted) {
        await _connection.setShouldReconnect(false);
        return false;
      }
      return true;
    } catch (error, stackTrace) {
      _xmppLogger.finer(_reconnectEnableFailedLog, error, stackTrace);
      return false;
    }
  }

  Future<ReconnectRequestOutcome> _dispatchReconnectRequest(
    ReconnectTrigger trigger, {
    required bool resetConnectingStateOnFailure,
  }) async {
    try {
      return await _connection.requestReconnect(trigger);
    } on Exception catch (error, stackTrace) {
      if (resetConnectingStateOnFailure &&
          connectionState == ConnectionState.connecting) {
        _setConnectionState(ConnectionState.notConnected);
      }
      _xmppLogger.warning(
        'Reconnect request failed during dispatch.',
        error,
        stackTrace,
      );
      return ReconnectRequestOutcome.ignored;
    }
  }

  Future<bool> _requestAutoFailureReconnect() async {
    if (!_synchronousConnection.isCompleted) {
      _xmppLogger.info(
        'Reconnect request ignored: synchronous connection incomplete.',
      );
      return false;
    }
    if (!_connection.hasConnectionSettings) {
      _xmppLogger.info(
        'Reconnect request ignored: missing connection settings.',
      );
      return false;
    }
    if (_connectInFlight) {
      _xmppLogger.info('Reconnect request ignored: connect already in flight.');
      return true;
    }
    if (!_sessionReconnectEnabled) {
      _xmppLogger.info(
        'Reconnect request ignored: session reconnect disabled.',
      );
      return false;
    }
    if (_reconnectBlocked) {
      _xmppLogger.info('Reconnect request ignored: reconnect blocked.');
      return false;
    }
    if (!await _enableReconnectIfNeeded()) {
      _xmppLogger.info('Reconnect request failed while enabling reconnection.');
      return false;
    }
    final outcome = await _dispatchReconnectRequest(
      ReconnectTrigger.autoFailure,
      resetConnectingStateOnFailure: false,
    );
    if (!outcome.accepted) {
      return false;
    }
    _xmppLogger.info(
      'Reconnect request dispatched: trigger=${ReconnectTrigger.autoFailure} '
      'outcome=$outcome '
      '${await _reconnectStateSummary()}',
    );
    return true;
  }

  Future<bool> _recoverFromStreamUndefinedCondition() async {
    final sm = _connection.getManager<XmppStreamManagementManager>();
    await sm?.resetState();
    await sm?.clearPersistedState();
    _reconnectBlocked = false;
    return requestReconnect(ReconnectTrigger.autoFailure);
  }

  Future<bool> _recoverFromIncomingStanzaQueueOverflow() async {
    if (!_sessionReconnectEnabled ||
        _connectInFlight ||
        !_synchronousConnection.isCompleted ||
        !_connection.hasConnectionSettings ||
        !databasesInitialized) {
      return false;
    }
    _xmppLogger.warning(
      'Recovering from incoming stanza queue overflow by reconnecting.',
    );
    _markCalendarArchiveReplayInterrupted();
    _reconnectBlocked = false;
    if (connectionState == ConnectionState.connected ||
        connectionState == ConnectionState.error) {
      _setConnectionState(ConnectionState.notConnected);
    }
    return requestReconnect(ReconnectTrigger.immediateRetry);
  }

  Future<bool> requestReconnect(ReconnectTrigger trigger) async {
    if (!_hasInitializedConnection) {
      _xmppLogger.info(
        'Reconnect request ignored: connection is not initialized. '
        'trigger=$trigger',
      );
      return false;
    }
    _xmppLogger.info(
      'Reconnect request started: trigger=$trigger '
      '${await _reconnectStateSummary()}',
    );
    if (_automaticReconnectPaused && trigger.keepsAutomaticReconnectPaused) {
      if (trigger == ReconnectTrigger.networkAvailable &&
          _clientLifecycleActive) {
        if (!await _restoreAutomaticReconnectAfterPause()) {
          _xmppLogger.info(
            'Reconnect request failed while restoring automatic reconnect '
            'after active network availability.',
          );
          return false;
        }
      } else {
        _xmppLogger.info(
          'Reconnect request ignored: automatic reconnect paused.',
        );
        return false;
      }
    }
    if (trigger == ReconnectTrigger.autoFailure) {
      return _requestAutoFailureReconnect();
    }
    if (!_synchronousConnection.isCompleted) {
      _xmppLogger.info(
        'Reconnect request ignored: synchronous connection incomplete.',
      );
      return false;
    }
    if (!_connection.hasConnectionSettings) {
      _xmppLogger.info(
        'Reconnect request ignored: missing connection settings.',
      );
      return false;
    }
    if (_connectInFlight) {
      _xmppLogger.info('Reconnect request ignored: connect already in flight.');
      return true;
    }
    if (_reconnectBlocked) {
      _xmppLogger.info('Reconnect request ignored: reconnect blocked.');
      return false;
    }
    if (!_sessionReconnectEnabled) {
      if (trigger != ReconnectTrigger.resume || !databasesInitialized) {
        _xmppLogger.info(
          'Reconnect request ignored: session reconnect disabled.',
        );
        return false;
      }
      if (!await _enableReconnectIfNeeded()) {
        _xmppLogger.info(
          'Reconnect request failed while enabling restored session.',
        );
        return false;
      }
      _sessionReconnectEnabled = true;
    }
    _ensureNetworkAvailabilityListener();
    if (connected) {
      _xmppLogger.info('Reconnect request ignored: already connected.');
      return true;
    }
    if (await _connection.isReconnecting() && !trigger.shouldBypassBackoff) {
      _xmppLogger.info(
        'Reconnect request ignored: lower reconnect already active.',
      );
      return true;
    }
    if (_automaticReconnectPaused &&
        trigger.clearsAutomaticReconnectPause &&
        !await _restoreAutomaticReconnectAfterPause()) {
      _xmppLogger.info(
        'Reconnect request failed while restoring automatic reconnect.',
      );
      return false;
    }
    if (!await _enableReconnectIfNeeded()) {
      _xmppLogger.info('Reconnect request failed while enabling reconnection.');
      return false;
    }
    if (trigger == ReconnectTrigger.resume &&
        connectionState == ConnectionState.connecting) {
      _refreshConnectingWatchdogIfActive();
    }
    if (trigger.shouldBypassBackoff &&
        connectionState != ConnectionState.connecting) {
      _setConnectionState(
        ConnectionState.connecting,
        scheduleConnectingWatchdog: false,
      );
    }
    if (_reconnectBlocked || !_synchronousConnection.isCompleted) {
      return false;
    }
    final outcome = await _dispatchReconnectRequest(
      trigger,
      resetConnectingStateOnFailure: trigger.shouldBypassBackoff,
    );
    if (!outcome.accepted) {
      if (trigger.shouldBypassBackoff &&
          connectionState == ConnectionState.connecting) {
        _setConnectionState(ConnectionState.notConnected);
      }
      return false;
    }
    _xmppLogger.info(
      'Reconnect request dispatched: trigger=$trigger '
      'outcome=$outcome '
      '${await _reconnectStateSummary()}',
    );
    return true;
  }

  Future<void> ensureConnected({
    ReconnectTrigger trigger = ReconnectTrigger.immediateRetry,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    if (!hasConnectionSettings) return;
    if (connectionState == ConnectionState.connected) return;
    final requested = await requestReconnect(trigger);
    if (connectionState == ConnectionState.connected) return;
    if (!requested) {
      throw XmppDisconnectedException();
    }
    await connectivityStream
        .firstWhere((state) => state == ConnectionState.connected)
        .timeout(timeout);
  }

  Future<bool> syncSessionState({
    Duration manualRefreshBootstrapTimeout = const Duration(seconds: 20),
  }) async {
    _xmppLogger.info(
      'Manual XMPP session sync started: '
      'hasSettings=$hasConnectionSettings '
      'connected=$connected '
      'connectionState=$connectionState '
      'mamNegotiated=$_hasMamNegotiatedStream '
      'mamResumed=$_mamNegotiationResumed.',
    );
    if (!hasConnectionSettings) {
      _xmppLogger.info('Manual XMPP session sync skipped: no settings.');
      return true;
    }
    if (!connected) {
      const negotiationTimeout = Duration(seconds: 20);
      _xmppLogger.info(
        'Manual XMPP session sync requesting reconnect: '
        'timeout=$negotiationTimeout.',
      );
      if (!await requestReconnect(ReconnectTrigger.immediateRetry)) {
        _xmppLogger.info(
          'Manual XMPP session sync failed: reconnect request was rejected.',
        );
        return XmppManualRefreshReport.failed(XmppRefreshStage.connection);
      }
      try {
        await _waitForStreamNegotiationsDone(timeout: negotiationTimeout);
        _xmppLogger.info(
          'Manual XMPP session sync stream negotiations completed: '
          'mamNegotiated=$_hasMamNegotiatedStream '
          'mamResumed=$_mamNegotiationResumed.',
        );
      } on TimeoutException catch (error, stackTrace) {
        _xmppLogger.warning(
          'Manual XMPP session sync timed out waiting for stream negotiations.',
          error,
          stackTrace,
        );
        return XmppManualRefreshReport.failed(XmppRefreshStage.connection);
      }
    }

    final stream = _bootstrapOperationEpoch;
    final joined = Map.of(_activeBootstrapOperations);
    final report = XmppManualRefreshReport.current;
    const mamHistoryPageSize = 50;
    final mamOutcome = await syncGlobalMamCatchUpForRefresh(
      pageSize: mamHistoryPageSize,
      handoffTimeout: manualRefreshBootstrapTimeout,
    );
    final acceptsMamOutcome = _isAcceptableSessionSyncMamOutcome(mamOutcome);
    _xmppLogger.info(
      'Manual XMPP session sync global MAM outcome: '
      'outcome=$mamOutcome '
      'accepted=$acceptsMamOutcome '
      'mamNegotiated=$_hasMamNegotiatedStream '
      'mamResumed=$_mamNegotiationResumed.',
    );
    if (!acceptsMamOutcome) {
      _xmppLogger.info(
        'Manual XMPP session sync failed: unacceptable MAM outcome=$mamOutcome.',
      );
      return XmppManualRefreshReport.failed(
        _archiveBlocklist != null &&
                _archiveBlocklist!.isCompleted &&
                !await _archiveBlocklist!.future
            ? XmppRefreshStage.blocklist
            : XmppRefreshStage.history,
      );
    }
    final _XmppBootstrapRunResult bootstrapResult;
    final pending = _manualBootstrap ??= _startManualBootstrap(
      report,
      stream == _bootstrapOperationEpoch ? joined : const {},
    );
    if (report != null) {
      pending.report?.attach(report, emitFailure: emitXmppOperation);
    }
    try {
      bootstrapResult = await pending.result.timeout(
        manualRefreshBootstrapTimeout,
      );
    } on TimeoutException catch (error, stackTrace) {
      _xmppLogger.warning(
        'Manual XMPP session sync timed out waiting for bootstrap operations: '
        'timeout=$manualRefreshBootstrapTimeout '
        'activeOperations=${_describeActiveBootstrapOperations()}.',
        error,
        stackTrace,
      );
      for (final entry in _activeBootstrapOperations.entries) {
        final operation = _bootstrapOperations[entry.key];
        if (operation != null &&
            !operation.finishAfterManualRefresh &&
            operation.triggers.contains(XmppBootstrapTrigger.manualRefresh)) {
          _recordManualBootstrapFailure(
            entry.value.activity.operations,
            entry.value.fallback,
            timedOut: true,
          );
        }
      }
      report?.recordTimedOutOperations(source: pending.report);
      SafeLogging.traceRefresh(
        'account sync deadline active=${_describeActiveBootstrapOperations()}',
      );
      return false;
    } finally {
      final shared = pending.report;
      if (report != null && shared != null) {
        report.failures.addAll(shared.failures);
        if (shared.hasUnattributedFailure) report.hasUnattributedFailure = true;
      }
    }
    if (bootstrapResult.hasPartialWork) {
      _xmppLogger.info(
        'Manual XMPP session sync bootstrap operations partially completed: '
        'aborted=${bootstrapResult.aborted} '
        'failedOperationCount=${bootstrapResult.failedOperationCount}.',
      );
      return false;
    }
    _xmppLogger.info(
      'Manual XMPP session sync bootstrap operations completed.',
    );
    _xmppLogger.info('Manual XMPP session sync completed.');
    return true;
  }

  ({Future<_XmppBootstrapRunResult> result, XmppManualRefreshReport? report})
  _startManualBootstrap(
    XmppManualRefreshReport? caller,
    Map<Object, _ActiveBootstrapOperation> joined,
  ) {
    Future<_XmppBootstrapRunResult> run() async {
      final epoch = _bootstrapOperationEpoch;
      try {
        return await _runBootstrapOperations(
          XmppBootstrapTrigger.manualRefresh,
          joined: joined,
          historyReady: true,
        );
      } finally {
        if (_bootstrapOperationEpoch == epoch) _manualBootstrap = null;
      }
    }

    if (caller == null) return (result: run(), report: null);
    final shared = XmppManualRefreshReport(
      isSessionCurrent: caller.isSessionCurrent,
    );
    return (
      result: shared.run(run, emitFailure: emitXmppOperation, sharedWork: true),
      report: shared,
    );
  }

  Future<void> _waitForStreamNegotiationsDone({
    Duration timeout = const Duration(seconds: 20),
  }) async {
    if (_hasMamNegotiatedStream) {
      return;
    }
    await _streamNegotiationsDone.future.timeout(timeout);
  }

  bool _isAcceptableSessionSyncMamOutcome(MamGlobalSyncOutcome outcome) {
    switch (outcome) {
      case MamGlobalSyncOutcome.completed:
      case MamGlobalSyncOutcome.skippedUnsupported:
      case MamGlobalSyncOutcome.skippedDenied:
      case MamGlobalSyncOutcome.skippedResumed:
        return true;
      case MamGlobalSyncOutcome.skippedInFlight:
      case MamGlobalSyncOutcome.failed:
        return false;
    }
  }

  Future<bool> ensureForegroundSocketIfActive() async {
    _xmppLogger.info(
      'ensureForegroundSocketIfActive invoked. '
      '${_foregroundMigrationStateSummary()}',
    );
    if (!withForeground) {
      _logForegroundMigrationSkip('withForeground disabled');
      return false;
    }
    if (connected && usingForegroundSocket && !_reconnectBlocked) {
      return true;
    }
    final lifecycleState = _lifecycleStateProvider();
    if (lifecycleState != null &&
        lifecycleState != AppLifecycleState.resumed &&
        lifecycleState != AppLifecycleState.inactive) {
      _logForegroundMigrationSkip(
        'app lifecycle is not active',
        lifecycleState: lifecycleState,
      );
      return false;
    }
    if (connectionState == ConnectionState.connecting) {
      _logForegroundMigrationSkip('connection already connecting');
      return false;
    }
    if (connectionState != ConnectionState.connected) {
      _logForegroundMigrationSkip('connection not connected');
      return false;
    }
    if (_reconnectBlocked) {
      _logForegroundMigrationSkip('reconnect blocked');
      return false;
    }
    if (!_sessionReconnectEnabled) {
      _logForegroundMigrationSkip('session reconnect disabled');
      return false;
    }
    if (_connectInFlight) {
      _logForegroundMigrationSkip('connect already in flight');
      return false;
    }
    final reconnecting = await _connection.isReconnecting();
    if (reconnecting) {
      _logForegroundMigrationSkip('lower reconnect already active');
      return false;
    }
    if (connectionState == ConnectionState.connected &&
        !_streamNegotiationsDone.isCompleted) {
      _logForegroundMigrationSkip('stream negotiations still in progress');
      return false;
    }
    if (!_connection.hasConnectionSettings) {
      _logForegroundMigrationSkip('missing connection settings');
      return false;
    }

    final existingSettings = _connection.connectionSettings;
    final existingJid = existingSettings.jid.toBare();
    final existingPassword = existingSettings.password;

    var warmupAcquired = false;
    try {
      _xmppLogger.info(
        'Acquiring foreground warmup lease before XMPP migration. '
        '${_foregroundMigrationStateSummary(lifecycleState: lifecycleState)}',
      );
      await foregroundTaskBridge.acquire(
        clientId: _foregroundSocketWarmupClientId,
        config: buildForegroundServiceConfig(
          notificationText:
              toBeginningOfSentenceCase(ConnectionState.connecting.name) ??
              ConnectionState.connecting.name,
        ),
      );
      warmupAcquired = true;
    } on Exception catch (error, stackTrace) {
      _xmppLogger.warning(
        'Failed to acquire foreground warmup lease for XMPP migration.',
        error,
        stackTrace,
      );
      return false;
    }

    final XmppConnection oldConnection = _connection;
    XmppConnection? foregroundAttemptConnection;
    try {
      _setConnectionState(
        ConnectionState.connecting,
        scheduleConnectingWatchdog: false,
      );
      _xmppLogger.info(
        'Migrating XMPP connection to foreground socket. '
        'fromSocket=${_socketWrapperLabel(oldConnection)}',
      );
      await _clearSelfPresenceOnDisconnect();
      await _eventSubscription?.cancel();
      _eventSubscription = null;

      await _omemoActivitySubscription?.cancel();
      _omemoActivitySubscription = null;

      try {
        await oldConnection.setShouldReconnect(false);
      } on Exception catch (error, stackTrace) {
        _xmppLogger.fine(
          'Failed to disable reconnection before foreground migration.',
          error,
          stackTrace,
        );
      }

      try {
        await oldConnection.disconnect();
      } on Exception catch (error, stackTrace) {
        _xmppLogger.fine(
          'Graceful disconnect failed before foreground migration.',
          error,
          stackTrace,
        );
      }

      final XmppConnection nextConnection = XmppConnection(
        socketWrapper: ForegroundSocketWrapper(),
      );
      foregroundAttemptConnection = nextConnection;
      await _replaceConnectedSession(
        nextConnection: nextConnection,
        jid: existingJid,
        password: existingPassword,
      );
      _xmppLogger.info(
        'Foreground socket migration completed. '
        '${_foregroundMigrationStateSummary(connection: _connection)}',
      );
      return _connection.socketWrapper is ForegroundSocketWrapper;
    } catch (error, stackTrace) {
      _xmppLogger.warning(
        'Foreground socket migration failed.',
        error.runtimeType,
        stackTrace,
      );
      if (foregroundAttemptConnection != null) {
        await _disposeForegroundConnectionAttempt(foregroundAttemptConnection);
        foregroundAttemptConnection = null;
      }
      if (error is XmppAuthenticationException) {
        _xmppLogger.warning(
          'Foreground socket migration hit an authentication failure; '
          'not retrying credentials on a direct socket.',
        );
        _setConnection(XmppConnection());
        _configureSocketCallbacks();
        _setConnectionState(ConnectionState.error);
        Error.throwWithStackTrace(error, stackTrace);
      }
      try {
        final XmppConnection fallbackConnection = XmppConnection();
        await _replaceConnectedSession(
          nextConnection: fallbackConnection,
          jid: existingJid,
          password: existingPassword,
        );
        _xmppLogger.info(
          'Foreground socket migration fell back to direct socket. '
          '${_foregroundMigrationStateSummary(connection: _connection)}',
        );
        return false;
      } catch (fallbackError, fallbackStackTrace) {
        _xmppLogger.warning(
          'Direct socket reconnect failed during foreground migration: ${fallbackError.runtimeType}.',
          fallbackError.runtimeType,
          fallbackStackTrace,
        );
        if (fallbackError is XmppAuthenticationException) {
          _setConnectionState(ConnectionState.error);
          return false;
        }
        try {
          await _connection.setShouldReconnect(true);
        } catch (error) {
          _xmppLogger.finer(
            'Failed to enable reconnection after foreground migration failure: ${error.runtimeType}.',
          );
        }
        await requestReconnect(ReconnectTrigger.foregroundMigration);
        return false;
      }
    } finally {
      if (warmupAcquired) {
        try {
          await foregroundTaskBridge.release(_foregroundSocketWarmupClientId);
        } on Exception catch (error, stackTrace) {
          _xmppLogger.finer(
            'Failed to release foreground warmup lease.',
            error,
            stackTrace,
          );
        }
      }
    }
  }

  Future<bool> disableForegroundSocketIfActive() async {
    _xmppLogger.info(
      'disableForegroundSocketIfActive invoked. '
      '${_foregroundMigrationStateSummary()}',
    );
    switch (foregroundSocketState) {
      case XmppForegroundSocketState.uninitialized:
      case XmppForegroundSocketState.direct:
        return true;
      case XmppForegroundSocketState.foreground:
        break;
    }
    if (_connectInFlight || connectionState == ConnectionState.connecting) {
      _xmppLogger.fine(
        'Foreground socket disable skipped because a connection attempt is active.',
      );
      return false;
    }

    final oldConnection = _connection;
    if (connectionState != ConnectionState.connected) {
      final epoch = _lifecycleEpoch;
      final settings = hasInMemoryReconnectContext
          ? oldConnection.connectionSettings
          : null;
      await _releaseForegroundConnection(oldConnection);
      _ensureConnectionEpoch(epoch);
      if (!identical(_connection, oldConnection)) return false;
      final directConnection = XmppConnection();
      _setConnection(directConnection);
      _configureSocketCallbacks();
      _setConnectionState(ConnectionState.notConnected);
      if (settings != null &&
          !_reconnectBlocked &&
          settings.jid.toBare() == _myJid?.toBare()) {
        try {
          await _attachMessageNotificationSubscription();
          _ensureConnectionEpoch(epoch);
          await _preparePrincipalReconnect(settings, epoch: epoch);
        } on Exception {
          if (epoch == _lifecycleEpoch &&
              identical(_connection, directConnection) &&
              !_reconnectBlocked &&
              settings.jid.toBare() == _myJid?.toBare()) {
            _setConnection(oldConnection);
            _configureSocketCallbacks();
            await _attachOmemoActivityStream(settings.jid);
            _ensureConnectionEpoch(epoch);
            await _attachXmppEventStream();
            _ensureConnectionEpoch(epoch);
            await _attachMessageNotificationSubscription();
          }
          rethrow;
        }
      }
      return true;
    }
    if (!_sessionReconnectEnabled ||
        _reconnectBlocked ||
        !oldConnection.hasConnectionSettings) {
      _xmppLogger.fine(
        'Foreground socket disable skipped because reconnect context is unavailable.',
      );
      return false;
    }

    final existingSettings = oldConnection.connectionSettings;
    final existingJid = existingSettings.jid.toBare();
    final existingPassword = existingSettings.password;
    var foregroundReleased = false;
    try {
      _setConnectionState(
        ConnectionState.connecting,
        scheduleConnectingWatchdog: false,
      );
      await _clearSelfPresenceOnDisconnect();
      await _eventSubscription?.cancel();
      _eventSubscription = null;
      await _omemoActivitySubscription?.cancel();
      _omemoActivitySubscription = null;

      await _releaseForegroundConnection(oldConnection);
      foregroundReleased = true;

      final nextConnection = XmppConnection();
      await _replaceConnectedSession(
        nextConnection: nextConnection,
        jid: existingJid,
        password: existingPassword,
      );
      _xmppLogger.info(
        'Foreground socket disabled; XMPP reconnected on direct socket. '
        '${_foregroundMigrationStateSummary(connection: _connection)}',
      );
      return true;
    } on Exception catch (error, stackTrace) {
      _xmppLogger.warning(
        'Failed to reconnect XMPP on direct socket while disabling foreground.',
        error,
        stackTrace,
      );
      if (error is XmppAuthenticationException) {
        _setConnectionState(ConnectionState.error);
        return foregroundReleased;
      }
      try {
        await _connection.setShouldReconnect(true);
      } on Exception catch (reconnectError, reconnectStackTrace) {
        _xmppLogger.fine(
          'Failed to restore reconnect policy after foreground disable failure.',
          reconnectError,
          reconnectStackTrace,
        );
      }
      if (foregroundReleased && connectionState == ConnectionState.connecting) {
        _setConnectionState(ConnectionState.notConnected);
      }
      await requestReconnect(ReconnectTrigger.foregroundMigration);
      return foregroundReleased;
    }
  }

  void _markForegroundServiceActiveForSocketIfNeeded() {
    if (_connection.socketWrapper is ForegroundSocketWrapper &&
        !foregroundServiceActive.value) {
      foregroundServiceActive.value = true;
    }
    if (_connection.socketWrapper is ForegroundSocketWrapper) {
      scheduleForegroundNotificationSnapshotPublish();
    }
  }

  Future<void> _releaseForegroundConnection(XmppConnection connection) async {
    try {
      await connection.setShouldReconnect(false);
    } on Exception catch (error, stackTrace) {
      _xmppLogger.fine(
        'Failed to disable reconnection before releasing foreground socket.',
        error,
        stackTrace,
      );
    }
    try {
      await connection.disconnect();
    } on Exception catch (error, stackTrace) {
      _xmppLogger.fine(
        'Graceful disconnect failed while releasing foreground socket.',
        error,
        stackTrace,
      );
    }
    try {
      await connection.reset();
    } on Exception catch (error, stackTrace) {
      _xmppLogger.fine(
        'Foreground socket reset failed while disabling foreground.',
        error,
        stackTrace,
      );
    }
    try {
      await connection.socketWrapper.closeStreams();
    } on Exception catch (error, stackTrace) {
      _xmppLogger.fine(
        'Failed to close foreground socket streams.',
        error,
        stackTrace,
      );
    }
  }

  Future<void> _disposeForegroundConnectionAttempt(
    XmppConnection connection,
  ) async {
    try {
      await connection.setShouldReconnect(false);
    } on Exception catch (error, stackTrace) {
      _xmppLogger.fine(
        'Failed to disable reconnection for abandoned foreground migration attempt.',
        error,
        stackTrace,
      );
    }
    try {
      await connection.reset();
    } on Exception catch (error, stackTrace) {
      _xmppLogger.fine(
        'Failed to reset abandoned foreground migration attempt.',
        error,
        stackTrace,
      );
    }
    try {
      await connection.socketWrapper.closeStreams();
    } on Exception catch (error, stackTrace) {
      _xmppLogger.fine(
        'Failed to close streams for abandoned foreground migration attempt.',
        error,
        stackTrace,
      );
    }
  }

  @override
  Future<void> _reset([Exception? e]) async {
    if (!needsReset) return;

    _messageNotificationJobs = <Future<void>>{};
    final wasConnected = connected;
    final loginConnection = _loginConnection;
    _loginConnection = null;
    _lifecycleEpoch += 1;
    _draftEditors.clear();
    _publishSendingDraftIds();
    _myJid = null;
    _synchronousConnection = Completer<void>();
    _setConnectionState(ConnectionState.notConnected);
    _pingController.stop();
    final shouldDisconnectMox =
        loginConnection != null ||
        wasConnected ||
        await _moxConnectionStateIsConnectedForReset();
    await _stopNetworkAvailabilityListener();
    await _clearSelfPresenceOnDisconnect();
    _connectInFlight = false;
    _automaticReconnectPaused = false;
    _consecutiveConnectTimeouts = 0;

    final isFatalError =
        e == null ||
        e is XmppAuthenticationException ||
        e is XmppDatabaseCreationException;
    if (isFatalError) {
      _sessionReconnectEnabled = false;
    }

    _xmppLogger.info(
      'Resetting${e == null ? '' : ' due to ${e.runtimeType}'}...',
    );
    _demoSeedAttempted = false;
    _demoOfflineMode = false;
    _resetDemoScript();
    _resetStableKeyCache();
    _clearMamSupportState();
    _mamSupportOverride = null;

    resetEventHandlers();

    try {
      await _connection.setShouldReconnect(false);
    } catch (error, stackTrace) {
      _xmppLogger.fine(
        'Failed to disable reconnection policy before reset.',
        error,
        stackTrace,
      );
    }

    await _runResetStep(
      'event subscription cancellation',
      () async => _eventSubscription?.cancel(),
    );
    _eventSubscription = null;

    await _runResetStep(
      'message subscription cancellation',
      () async => _messageSubscription?.cancel(),
    );
    _messageSubscription = null;

    await _omemoActivitySubscription?.cancel();
    _omemoActivitySubscription = null;
    _foregroundNotificationDedupeKeys.clear();

    await _runResetStep('manager stream drain', _closeManagerStreams);

    if (shouldDisconnectMox) {
      try {
        await _connection.setShouldReconnect(false);
        await _runResetStep(
          'protocol disconnect',
          loginConnection != null && identical(loginConnection, _connection)
              ? loginConnection.cancelPendingLogin
              : _connection.disconnect,
        );
        _xmppLogger.info('Gracefully disconnected.');
      } catch (e, s) {
        _xmppLogger.severe(
          'Graceful disconnect failed. Closing forcefully...',
          e,
          s,
        );
      }
    }
    if (_connection.socketWrapper is ForegroundSocketWrapper) {
      await _runResetStep('foreground socket release', _connection.reset);
    }
    await _runResetStep(
      'socket stream drain',
      _connection.socketWrapper.closeStreams,
    );
    _setConnection(await _connectionFactory());
    _configureSocketCallbacks();
    if (_activeDbOperations != 0) {
      await _runResetStep(
        'database operation drain',
        () async => _dbOperationsDrained?.future,
      );
    }

    final previousStateStore = _stateStore;
    final previousDatabase = _database;
    _stateStore = ImpatientCompleter(Completer<XmppStateStore>());
    _database = ImpatientCompleter(Completer<XmppDatabase>());
    _notifyDatabaseReloaded();

    if (!previousStateStore.isCompleted) {
      _xmppLogger.warning('Cancelling state store initialization...');
      previousStateStore.completeError(XmppAbortedException());
    } else {
      _xmppLogger.info('Closing state store...');
      await _runResetStep(
        'state store close',
        () async => previousStateStore.value?.close(),
      );
    }

    if (!previousDatabase.isCompleted) {
      _xmppLogger.warning('Cancelling database initialization...');
      previousDatabase.completeError(XmppAbortedException());
    } else {
      _xmppLogger.info('Closing database...');
      await _runResetStep(
        'database close',
        () async => previousDatabase.value?.close(),
      );
    }
    _databasePrefix = null;
    _cachedChatList = null;

    await super._reset();
    await _resetStreamControllers();

    final residuals = <String>[];
    if (_messageStream.hasListener) residuals.add('messageStream');
    // if (_omemoManager.isCompleted) residuals.add('omemoManager');
    if (_myJid != null) residuals.add('myJid');
    if (_eventSubscription != null) residuals.add('eventSubscription');
    if (_messageSubscription != null) residuals.add('messageSubscription');
    if (_omemoActivitySubscription != null) {
      residuals.add('omemoActivitySubscription');
    }
    if (_stateStore.isCompleted) residuals.add('stateStore');
    if (_database.isCompleted) residuals.add('database');
    if (_synchronousConnection.isCompleted) {
      residuals.add('synchronousConnection');
    }

    if (residuals.isNotEmpty) {
      _xmppLogger.severe('Reset left residual state: ${residuals.join(', ')}');
    }

    assert(residuals.isEmpty);
  }

  Future<T> _runResetStep<T>(
    String phase,
    Future<T> Function() operation,
  ) async {
    final elapsed = Stopwatch()..start();
    Logger(
      SafeLogging.profileTraceLoggerName,
    ).info('XMPP reset: $phase started');
    try {
      return await operation();
    } finally {
      Logger(SafeLogging.profileTraceLoggerName).info(
        'XMPP reset: $phase finished elapsedMs=${elapsed.elapsedMilliseconds}',
      );
    }
  }

  Future<bool> _moxConnectionStateIsConnectedForReset() async {
    try {
      return await _connection.getConnectionState() ==
          ConnectionState.connected;
    } on Exception catch (error, stackTrace) {
      _xmppLogger.fine(
        'Failed to read mox connection state before reset.',
        error,
        stackTrace,
      );
      return false;
    }
  }

  Future<void> _closeManagerStreams() async {
    await _connection.getManager<PubSubHubManager>()?.close();
  }

  Future<void> _resetStreamControllers() async {
    if (_linkedBlockingChanges.isClosed) {
      _linkedBlockingChanges = StreamController<void>.broadcast();
    }
    if (_messageRequestPolicyChanges.isClosed) {
      _messageRequestPolicyChanges =
          StreamController<UnknownSenderPolicy>.broadcast();
    }
    if (_databaseReloadController.isClosed) {
      _databaseReloadController = StreamController<void>.broadcast(sync: true);
    }
    if (_authenticationFailureController.isClosed) {
      _authenticationFailureController = StreamController<String>.broadcast();
    }
    if (_selfAvatarHydratingController.isClosed) {
      _selfAvatarHydratingController = StreamController<bool>.broadcast(
        sync: true,
      );
    }
    if (_xmppOperationController.isClosed) {
      _xmppOperationController =
          StreamController<XmppOperationEvent>.broadcast();
    }
    if (_mailPushHintController.isClosed) {
      _mailPushHintController = StreamController<XmppMailPushHint>.broadcast(
        sync: true,
      );
    }
    if (_addressBlockSyncUpdateController.isClosed) {
      _addressBlockSyncUpdateController =
          StreamController<anti_abuse.AddressBlockSyncUpdate>.broadcast();
    }
    if (_connectivityStream.isClosed) {
      _connectivityStream = StreamController<ConnectionState>.broadcast();
    }
    if (_streamNegotiationsDone.isCompleted) {
      _streamNegotiationsDone = Completer<void>();
    }
    _syncedEditsReady.value = false;
  }

  Future<void> _closeStreamControllers() async {
    await _linkedBlockingChanges.close();
    if (!_messageRequestPolicyChanges.isClosed) {
      await _messageRequestPolicyChanges.close();
    }
    if (!_databaseReloadController.isClosed) {
      await _databaseReloadController.close();
    }
    if (!_authenticationFailureController.isClosed) {
      await _authenticationFailureController.close();
    }
    if (!_selfAvatarHydratingController.isClosed) {
      await _selfAvatarHydratingController.close();
    }
    if (!_xmppOperationController.isClosed) {
      await _xmppOperationController.close();
    }
    if (!_mailPushHintController.isClosed) {
      await _mailPushHintController.close();
    }
    if (!_addressBlockSyncUpdateController.isClosed) {
      await _addressBlockSyncUpdateController.close();
    }
    if (!_connectivityStream.isClosed) {
      await _connectivityStream.close();
    }
  }

  Future<void> close() async {
    _messageNotificationJobs = <Future<void>>{};
    _cancelConnectingWatchdog();
    await _foregroundNotificationShownSubscription.cancel();
    if (_hasInitializedConnection) {
      final connection = _connection;
      await connection.getManager<PubSubManager>()?.disposeSupport();
      await _reset();
    }
    await _closeStreamControllers();
    await _sendingDraftIdsController.close();
    if (!_mamSupportController.isClosed) {
      await _mamSupportController.close();
    }
    if (!_messageStream.isClosed) {
      await _messageStream.close();
    }
    await _closeDemoScript();
    _instance = null;
  }

  Completer<T> _getDatabaseCompleter<T>() => switch (T) {
    == XmppStateStore => _stateStore.completer as Completer<T>,
    == XmppDatabase => _database.completer as Completer<T>,
    _ => throw UnimplementedError('No database of type: $T exists.'),
  };

  @override
  Future<V> _dbOpReturning<D extends Database, V>(
    FutureOr<V> Function(D) operation,
  ) async {
    _xmppLogger.fine('Retrieving completer for $D...');
    final operationEpoch = _lifecycleEpoch;

    try {
      if (operationEpoch != _lifecycleEpoch ||
          !_synchronousConnection.isCompleted ||
          _myJid == null) {
        throw XmppAbortedException();
      }
      _xmppLogger.fine('Awaiting completer for $D...');
      final db = await _getDatabaseCompleter<D>().future;
      _xmppLogger.fine('Completed completer for $D.');
      if (operationEpoch != _lifecycleEpoch ||
          !_synchronousConnection.isCompleted ||
          _myJid == null) {
        throw XmppAbortedException();
      }
      _activeDbOperations += 1;
      _dbOperationsDrained ??= Completer<void>();
      try {
        final value = await operation(db);
        if (operationEpoch != _lifecycleEpoch) {
          throw XmppAbortedException();
        }
        return value;
      } finally {
        if (_activeDbOperations != 0) {
          _activeDbOperations -= 1;
          if (_activeDbOperations == 0) {
            final dbOperationsDrained = _dbOperationsDrained;
            if (dbOperationsDrained != null &&
                !dbOperationsDrained.isCompleted) {
              dbOperationsDrained.complete();
            }
            _dbOperationsDrained = null;
          }
        }
      }
    } on XmppAbortedException catch (e, s) {
      _xmppLogger.finer('Owner called reset before $D initialized.', e, s);
      rethrow;
    } on DraftMutationException {
      rethrow;
    } on XmppException {
      rethrow;
    } on Exception catch (e, s) {
      _xmppLogger.severe('Unexpected exception during operation on $D.', e, s);
      throw XmppUnknownException(e);
    }
  }

  @override
  Future<void> _dbOp<T extends Database>(
    FutureOr<void> Function(T) operation, {
    bool awaitDatabase = false,
  }) async {
    _xmppLogger.fine('Retrieving completer for $T...');
    final operationEpoch = _lifecycleEpoch;

    final completer = _getDatabaseCompleter<T>();

    if (!awaitDatabase && !completer.isCompleted) return;

    try {
      if (operationEpoch != _lifecycleEpoch ||
          !_synchronousConnection.isCompleted ||
          _myJid == null) {
        throw XmppAbortedException();
      }
      _xmppLogger.fine('Awaiting completer for $T...');
      final db = await completer.future;
      _xmppLogger.fine('Completed completer for $T.');
      if (operationEpoch != _lifecycleEpoch ||
          !_synchronousConnection.isCompleted ||
          _myJid == null) {
        throw XmppAbortedException();
      }
      _activeDbOperations += 1;
      _dbOperationsDrained ??= Completer<void>();
      try {
        await operation(db);
        if (operationEpoch != _lifecycleEpoch) {
          throw XmppAbortedException();
        }
      } finally {
        if (_activeDbOperations != 0) {
          _activeDbOperations -= 1;
          if (_activeDbOperations == 0) {
            final dbOperationsDrained = _dbOperationsDrained;
            if (dbOperationsDrained != null &&
                !dbOperationsDrained.isCompleted) {
              dbOperationsDrained.complete();
            }
            _dbOperationsDrained = null;
          }
        }
      }
      return;
    } on XmppAbortedException catch (_) {
      return;
    } on DraftMutationException {
      rethrow;
    } on XmppException {
      rethrow;
    } on Exception catch (e, s) {
      _xmppLogger.severe('Unexpected exception during operation on $T.', e, s);
      throw XmppUnknownException(e);
    }
  }

  @override
  List<int> secureBytes(int length) {
    final random = math.Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  static String generateResource() =>
      'axi.${generateRandomString(length: 7, seed: DateTime.now().millisecondsSinceEpoch)}';
}

class XmppClientNegotiator extends mox.ClientToServerNegotiator {
  XmppClientNegotiator() : super();

  void Function()? onEndpointAccepted;

  @override
  void register(
    mox.NegotiationsDoneCallback onNegotiationsDone,
    mox.ErrorCallback handleError,
    mox.IsAuthenticatedFunction isAuthenticated,
    mox.SendNonzaFunction sendNonza,
    mox.GetConnectionSettingsFunction getConnectionSettings,
    mox.ResetStreamParserFunction resetStreamParser,
  ) {
    super.register(
      () async {
        onEndpointAccepted?.call();
        await onNegotiationsDone();
      },
      handleError,
      isAuthenticated,
      sendNonza,
      getConnectionSettings,
      resetStreamParser,
    );
  }
}

class XmppStartTlsNegotiator extends mox.StartTlsNegotiator {
  @override
  bool matchesFeature(List<mox.XMLNode> features) =>
      !attributes.getSocket().isSecure() && super.matchesFeature(features);
}

class XmppTlsRequirementNegotiator extends mox.XmppFeatureNegotiatorBase {
  XmppTlsRequirementNegotiator()
    : super(
        _tlsRequirementNegotiatorPriority,
        _tlsRequirementSendStreamHeader,
        _tlsRequirementNegotiatorXmlns,
        _tlsRequirementNegotiatorId,
      );

  @override
  bool matchesFeature(List<mox.XMLNode> features) =>
      _tlsRequirementMatchesAllFeatures;

  @override
  Future<moxlib.Result<mox.NegotiatorState, mox.NegotiatorError>> negotiate(
    mox.XMLNode nonza,
  ) async {
    if (attributes.getSocket().isSecure()) {
      return const moxlib.Result(mox.NegotiatorState.done);
    }
    if (!_hasStartTlsFeature(nonza)) {
      return moxlib.Result(_XmppTlsRequiredError());
    }
    return const moxlib.Result(mox.NegotiatorState.done);
  }

  bool _hasStartTlsFeature(mox.XMLNode nonza) {
    if (nonza.tag != _streamFeaturesTag) {
      return _tlsRequirementNonFeatureDefault;
    }
    return nonza.children.any(
      (feature) => feature.attributes['xmlns'] == mox.startTlsXmlns,
    );
  }
}

class _XmppTlsRequiredError extends mox.NegotiatorError {
  _XmppTlsRequiredError();

  @override
  bool isRecoverable() => _tlsRequirementErrorRecoverable;

  @override
  String toString() => _tlsRequirementErrorMessage;
}

class XmppResourceNegotiator extends mox.ResourceBindingNegotiator {
  XmppResourceNegotiator({required this.resource}) : super();

  final String resource;

  bool _attempted = false;

  @override
  Future<moxlib.Result<mox.NegotiatorState, mox.NegotiatorError>> negotiate(
    mox.XMLNode nonza,
  ) async {
    if (!_attempted) {
      final stanza = mox.XMLNode.xmlns(
        tag: 'iq',
        xmlns: mox.stanzaXmlns,
        attributes: {'type': 'set', 'id': const Uuid().v4()},
        children: [
          mox.XMLNode.xmlns(
            tag: 'bind',
            xmlns: mox.bindXmlns,
            children: [mox.XMLNode(tag: 'resource', text: resource)],
          ),
        ],
      );

      _attempted = true;
      attributes.sendNonza(stanza);
      return const moxlib.Result(mox.NegotiatorState.ready);
    } else {
      if (nonza.tag != 'iq' || nonza.attributes['type'] != 'result') {
        return moxlib.Result(mox.ResourceBindingFailedError());
      }

      final bind = nonza.firstTag('bind')!;
      final rawJid = bind.firstTag('jid')!.innerText();
      final resource = mox.JID.fromString(rawJid).resource;
      attributes.setResource(resource);
      return const moxlib.Result(mox.NegotiatorState.done);
    }
  }

  @override
  void reset() {
    _attempted = false;
    super.reset();
  }
}

final class _ListConversionSink<T> implements Sink<List<T>> {
  _ListConversionSink(this._onData);

  final void Function(List<T>) _onData;

  @override
  void add(List<T> data) => _onData(data);

  @override
  void close() {}
}

final class _ChunkedConversionBuffer<S, T> {
  _ChunkedConversionBuffer(Converter<S, List<T>> converter) {
    _outputSink = _ListConversionSink<T>(_results.addAll);
    _inputSink = converter.startChunkedConversion(_outputSink);
  }

  final List<T> _results = List<T>.empty(growable: true);
  late Sink<List<T>> _outputSink;
  late Sink<S> _inputSink;

  void close() {
    _inputSink.close();
    _outputSink.close();
  }

  List<T> convert(S input) {
    _results.clear();
    _inputSink.add(input);
    return _results;
  }
}

enum _XmppStanzaGuardResult { allowed, oversize, depthExceeded, malformed }

final class _XmppStanzaSizeGuard {
  _XmppStanzaSizeGuard({
    required this.maxStanzaBytes,
    required this.maxStanzaDepth,
  });

  final int maxStanzaBytes;
  final int maxStanzaDepth;
  var _inStream = false;
  var _depth = 0;
  var _currentStanzaBytes = 0;
  _ChunkedConversionBuffer<String, XmlEvent> _eventBuffer =
      _ChunkedConversionBuffer<String, XmlEvent>(XmlEventDecoder());

  _XmppStanzaGuardResult evaluateChunk(String data) {
    final chunkBytes = utf8ByteLength(data);
    var stanzaTouched = _inStream && _depth > 0;
    var endedTopLevel = false;
    try {
      final events = _eventBuffer.convert(data);
      for (final event in events) {
        if (event is XmlStartElementEvent) {
          if (event.name == 'stream:stream') {
            _inStream = true;
            if (event.isSelfClosing) {
              _resetCounters();
            }
            continue;
          }
          if (_inStream) {
            _depth += 1;
            stanzaTouched = true;
            if (_depth > maxStanzaDepth) {
              return _XmppStanzaGuardResult.depthExceeded;
            }
            if (event.isSelfClosing) {
              _depth -= 1;
              if (_depth == 0) {
                endedTopLevel = true;
              }
            }
          }
          continue;
        }
        if (event is XmlEndElementEvent) {
          if (event.name == 'stream:stream') {
            _resetCounters();
            continue;
          }
          if (_inStream && _depth > 0) {
            _depth -= 1;
            if (_depth == 0) {
              endedTopLevel = true;
            }
          }
        }
      }
    } on Exception {
      return _XmppStanzaGuardResult.malformed;
    }

    if (stanzaTouched) {
      _currentStanzaBytes += chunkBytes;
      if (_currentStanzaBytes > maxStanzaBytes) {
        return _XmppStanzaGuardResult.oversize;
      }
    }

    if (_inStream && _depth == 0 && endedTopLevel) {
      _currentStanzaBytes = 0;
    }
    return _XmppStanzaGuardResult.allowed;
  }

  void reset() {
    _resetCounters();
    try {
      _eventBuffer.close();
    } on Exception {
      // ignore; stream parser may already be closed
    }
    _eventBuffer = _ChunkedConversionBuffer<String, XmlEvent>(
      XmlEventDecoder(),
    );
  }

  void _resetCounters() {
    _inStream = false;
    _depth = 0;
    _currentStanzaBytes = 0;
  }
}

abstract class XmppTrafficTracker {
  DateTime? get lastIncomingAt;
  DateTime? get lastOutgoingAt;
}

enum _SocketConnectResult { connected, failed, tlsFailed, superseded }

enum _XmppConnectOperationState { active, cancelled, completed }

enum _XmppSocketConnectLifecycle { accepting, quiesced }

final class _XmppConnectOperation {
  _XmppConnectOperation(this.timeout) {
    _timer = Timer(timeout, cancel);
  }

  final Duration timeout;
  final Stopwatch _elapsed = Stopwatch()..start();
  late Timer _timer;
  _XmppConnectOperationState _state = _XmppConnectOperationState.active;
  ConnectionTask<Socket>? _dialTask;
  Socket? _pendingSocket;
  final Completer<void> _cancelled = Completer<void>();

  Duration get remaining {
    final value = timeout - _elapsed.elapsed;
    return value.isNegative ? Duration.zero : value;
  }

  bool get isActive =>
      _state == _XmppConnectOperationState.active && remaining > Duration.zero;

  Future<Socket> dial(String host, int port) async {
    final taskDeadline = _remainingOrThrow();
    final taskFuture = Socket.startConnect(host, port);
    final task = await taskFuture.timeout(
      taskDeadline,
      onTimeout: () {
        cancel();
        fireAndForget(() async {
          try {
            final lateTask = await taskFuture;
            lateTask.cancel();
          } on SocketException {
          }
        }, operationName: 'XmppSocket.cancelLateConnectionTask');
        throw TimeoutException('XMPP connection deadline elapsed.');
      },
    );
    if (!isActive) {
      task.cancel();
      throw TimeoutException('XMPP connection operation was cancelled.');
    }
    _dialTask = task;
    final attemptLimit = remaining < const Duration(seconds: 5)
        ? remaining
        : const Duration(seconds: 5);
    try {
      final socket = await task.socket.timeout(
        attemptLimit,
        onTimeout: () {
          task.cancel();
          throw TimeoutException('XMPP endpoint connection timed out.');
        },
      );
      if (!isActive) {
        socket.destroy();
        throw TimeoutException('XMPP connection operation was cancelled.');
      }
      _pendingSocket = socket;
      return socket;
    } finally {
      if (identical(_dialTask, task)) {
        _dialTask = null;
      }
    }
  }

  Future<T> waitForTls<T extends Socket>(
    Socket socket,
    Future<T> Function() startHandshake,
  ) {
    final handshakeTimeout = _remainingOrThrow();
    return startHandshake().timeout(
      handshakeTimeout,
      onTimeout: () {
        socket.destroy();
        cancel();
        throw TimeoutException('XMPP TLS handshake timed out.');
      },
    );
  }

  Future<List<XmppEndpoint>> waitForEndpointDiscovery(
    Future<List<XmppEndpoint>> operation,
  ) => Future.any(<Future<List<XmppEndpoint>>>[
    operation,
    _cancelled.future.then<List<XmppEndpoint>>(
      (_) => throw TimeoutException('XMPP connection operation was cancelled.'),
    ),
  ]);

  void release(Socket socket) {
    if (identical(_pendingSocket, socket)) {
      _pendingSocket = null;
    }
  }

  void complete() {
    _pendingSocket = null;
    if (_state != _XmppConnectOperationState.active) return;
    _state = _XmppConnectOperationState.completed;
    _timer.cancel();
    _elapsed.stop();
  }

  void cancel() {
    if (_state != _XmppConnectOperationState.active) return;
    _state = _XmppConnectOperationState.cancelled;
    _timer.cancel();
    _elapsed.stop();
    _cancelled.complete();
    _dialTask?.cancel();
    _dialTask = null;
    _pendingSocket?.destroy();
    _pendingSocket = null;
  }

  Duration _remainingOrThrow() {
    final value = remaining;
    if (!isActive || value == Duration.zero) {
      cancel();
      throw TimeoutException('XMPP connection deadline elapsed.');
    }
    return value;
  }
}

class XmppSocketWrapper implements mox.BaseSocketWrapper, XmppTrafficTracker {
  XmppSocketWrapper();

  static final _log = Logger('XmppSocketWrapper');
  static const _socketClosedWithErrorLog = 'Socket closed with error.';
  static const TlsProtocolVersion _minTlsProtocolVersion =
      TlsProtocolVersion.tls1_2;
  static const Duration _connectOperationTimeout = Duration(seconds: 20);
  static final _partialXmlReference = RegExp(
    r'&(?:[a-z]{0,4}|#(?:[0-9]{0,7}|x[0-9a-fA-F]{0,6}))$',
  );
  static const String _xmlDoctypeToken = '<!doctype';
  static const String _xmlEntityToken = '<!entity';
  static const int _xmlTokenCarryLength =
      _xmlDoctypeToken.length > _xmlEntityToken.length
      ? _xmlDoctypeToken.length - 1
      : _xmlEntityToken.length - 1;
  static const String _xmlForbiddenLog =
      'Blocked XML containing DTD/entity declaration.';
  static const String _xmlForbiddenError =
      'XML DTD/entity declarations are not supported.';
  static const String _stanzaOversizeError =
      'Incoming stanza exceeds size limit.';
  static const String _stanzaDepthError =
      'Incoming stanza exceeds nesting depth limit.';
  static const String _stanzaMalformedError =
      'Incoming stanza rejected due to parse error.';
  static const String _socketCancelFailedLog =
      'Failed to cancel socket subscription.';
  static const String _cancelSocketSubscriptionOperationName =
      'XmppService.cancelSocketSubscription';

  final StreamController<String> _dataStream = StreamController.broadcast();
  final StreamController<mox.XmppSocketEvent> _eventStream =
      StreamController.broadcast();
  final _XmppStanzaSizeGuard _stanzaSizeGuard = _XmppStanzaSizeGuard(
    maxStanzaBytes: maxXmppStanzaBytes,
    maxStanzaDepth: maxXmppStanzaDepth,
  );

  void Function()? _onConnectSuccess;
  void Function(SocketException error)? _onConnectError;
  FutureOr<void> Function()? _onConnectFailure;
  Socket? _socket;
  StreamSubscription<dynamic>? _socketSubscription;
  _XmppConnectOperation? _connectOperation;
  final Set<Completer<void>> _connectInvocations = <Completer<void>>{};
  final Set<Socket> _expectedClosures = {};
  ({String domain, List<XmppEndpoint> remaining})? _activeEndpointAttempt;
  ({String domain, List<XmppEndpoint> endpoints})? _retryEndpointCandidates;
  ({
    String domain,
    String? host,
    int? port,
    XmppEndpointSecurity security,
    Future<List<XmppEndpoint>> result,
    Completer<void> settled,
  })?
  _endpointResolution;
  _XmppSocketConnectLifecycle _connectLifecycle =
      _XmppSocketConnectLifecycle.accepting;
  int _connectGeneration = 0;
  bool _secure = false;
  XmppEndpointSecurity? _explicitEndpointSecurity;
  XmppEndpointSecurity? _connectedEndpointSecurity;
  bool _streamsClosed = false;
  String _xmlTokenCarry = '';
  DateTime? _lastIncomingAt;
  DateTime? _lastOutgoingAt;

  @override
  bool isSecure() => _secure;

  XmppEndpointSecurity? get connectedEndpointSecurity =>
      _connectedEndpointSecurity;

  void setExplicitEndpointSecurity(XmppEndpointSecurity? security) {
    _explicitEndpointSecurity = security;
  }

  void restoreConnectedEndpointSecurity(XmppEndpointSecurity? security) {
    _connectedEndpointSecurity = security;
  }

  List<XmppEndpoint> get remainingEndpointCandidates =>
      _activeEndpointAttempt?.remaining ?? const <XmppEndpoint>[];

  bool get hasRetryEndpointCandidates =>
      _retryEndpointCandidates?.endpoints.isNotEmpty ?? false;

  void rejectConnectedEndpointBeforeAuthentication() {
    final attempt = _activeEndpointAttempt;
    _activeEndpointAttempt = null;
    _retryEndpointCandidates = attempt == null || attempt.remaining.isEmpty
        ? null
        : (domain: attempt.domain, endpoints: attempt.remaining);
  }

  void acceptConnectedEndpoint() {
    _activeEndpointAttempt = null;
    _retryEndpointCandidates = null;
  }

  @override
  bool managesKeepalives() => false;

  @override
  bool whitespacePingAllowed() => true;

  @override
  DateTime? get lastIncomingAt => _lastIncomingAt;

  @override
  DateTime? get lastOutgoingAt => _lastOutgoingAt;

  void _recordIncomingTraffic() {
    _lastIncomingAt = DateTime.timestamp();
  }

  void _recordOutgoingTraffic() {
    _lastOutgoingAt = DateTime.timestamp();
  }

  void registerConnectionCallbacks({
    void Function()? onConnectSuccess,
    void Function(SocketException error)? onConnectError,
    FutureOr<void> Function()? onConnectFailure,
  }) {
    _onConnectSuccess = onConnectSuccess;
    _onConnectError = onConnectError;
    _onConnectFailure = onConnectFailure;
  }

  void destroy() {
    _cancelConnectOperation();
    _cancelSocketSubscription(_socketSubscription);
  }

  void _destroySocketQuietly(Socket socket) {
    try {
      socket.destroy();
    } catch (error) {
      _log.warning('Closing socket threw exception: $error');
    }
  }

  SecurityContext _securityContext() => SecurityContext(withTrustedRoots: true)
    ..minimumTlsProtocolVersion = _minTlsProtocolVersion
    ..allowLegacyUnsafeRenegotiation = false;

  Future<SecureSocket> _secureXmppSocket(
    Socket socket,
    String domain,
    _XmppConnectOperation operation,
  ) => operation.waitForTls(
    socket,
    () => SecureSocket.secure(
      socket,
      host: domain,
      context: _securityContext(),
      supportedProtocols: const [mox.xmppClientALPNId],
    ),
  );

  Future<({_SocketConnectResult result, SocketException? socketError})>
  _endpointConnect(
    String domain,
    XmppEndpoint endpoint,
    _XmppConnectOperation operation,
  ) async {
    final currentSocket = _socket;
    Socket? openedSocket;
    try {
      openedSocket = await operation.dial(endpoint.host, endpoint.port);
      late Socket connectedSocket;
      switch (endpoint.security) {
        case XmppEndpointSecurity.startTls:
          connectedSocket = openedSocket;
        case XmppEndpointSecurity.directTls:
          connectedSocket = await _secureXmppSocket(
            openedSocket,
            domain,
            operation,
          );
      }
      if (!operation.isActive) {
        _destroySocketQuietly(connectedSocket);
        operation.release(openedSocket);
        return (result: _SocketConnectResult.failed, socketError: null);
      }
      if (!identical(_socket, currentSocket)) {
        _log.fine(
          'Discarding socket connection result because the active socket changed while dialing.',
        );
        _destroySocketQuietly(connectedSocket);
        operation.release(openedSocket);
        return (result: _SocketConnectResult.superseded, socketError: null);
      }

      _socket = connectedSocket;
      _secure = endpoint.security == XmppEndpointSecurity.directTls;
      _connectedEndpointSecurity = endpoint.security;
      if (endpoint.security == XmppEndpointSecurity.directTls) {
        operation.complete();
        _connectOperation = null;
      }
      _onConnectSuccess?.call();
      _log.finest('XMPP endpoint connection succeeded.');

      if (currentSocket != null && !identical(currentSocket, connectedSocket)) {
        _expectedClosures.add(currentSocket);
        _destroySocketQuietly(currentSocket);
      }
      return (result: _SocketConnectResult.connected, socketError: null);
    } on SocketException catch (error) {
      if (openedSocket case final socket?) operation.release(socket);
      openedSocket?.destroy();
      _log.finest('Socket connection failed: $error');
      return (result: _SocketConnectResult.failed, socketError: error);
    } on TlsException catch (error) {
      if (openedSocket case final socket?) operation.release(socket);
      openedSocket?.destroy();
      _log.finest('Direct TLS connection failed: $error');
      return (result: _SocketConnectResult.tlsFailed, socketError: null);
    } on Exception catch (error) {
      if (openedSocket case final socket?) operation.release(socket);
      openedSocket?.destroy();
      _log.finest('XMPP endpoint connection failed: $error');
      return (result: _SocketConnectResult.failed, socketError: null);
    }
  }

  @override
  Future<bool> connect(String domain, {String? host, int? port}) =>
      _trackConnectInvocation(
        startsConnection: true,
        run: (generation) async {
          _secure = false;
          try {
            final normalizedDomain = xmppDomainToAscii(domain);
            if (host == null || host.trim().isEmpty) {
              final retryEndpoints = _takeRetryEndpointCandidates(
                normalizedDomain,
              );
              if (retryEndpoints != null) {
                return await _connectToResolvedEndpoints(
                  normalizedDomain,
                  retryEndpoints,
                  timeout: _connectOperationTimeout,
                  generation: generation,
                );
              }
            } else {
              acceptConnectedEndpoint();
            }
            _cancelConnectOperation();
            final resolutionOperation = _XmppConnectOperation(
              _connectOperationTimeout,
            );
            _connectOperation = resolutionOperation;
            final endpointResolution = _resolveEndpointsSingleFlight(
              normalizedDomain,
              host: host,
              port: port,
              explicitEndpointSecurity:
                  _explicitEndpointSecurity ??
                  _connectedEndpointSecurity ??
                  XmppEndpointSecurity.startTls,
            );
            late final List<XmppEndpoint> endpoints;
            try {
              endpoints = await resolutionOperation.waitForEndpointDiscovery(
                endpointResolution,
              );
            } on TimeoutException {
              if (identical(_endpointResolution?.result, endpointResolution)) {
                _endpointResolution = null;
              }
              rethrow;
            } finally {
              resolutionOperation.complete();
              if (identical(_connectOperation, resolutionOperation)) {
                _connectOperation = null;
              }
            }
            if (!_connectInvocationIsCurrent(generation)) return false;
            return await _connectToResolvedEndpoints(
              normalizedDomain,
              endpoints,
              timeout: _connectOperationTimeout,
              generation: generation,
            );
          } on FormatException catch (error) {
            if (!_connectInvocationIsCurrent(generation)) return false;
            _log.warning('XMPP endpoint discovery failed: $error');
            await _onConnectFailure?.call();
            return false;
          } on XmppEndpointResolutionException catch (error) {
            if (!_connectInvocationIsCurrent(generation)) return false;
            _log.warning('XMPP endpoint discovery failed: $error');
            await _onConnectFailure?.call();
            return false;
          } on TimeoutException catch (error) {
            if (!_connectInvocationIsCurrent(generation)) return false;
            _log.warning('XMPP endpoint discovery timed out: $error');
            await _onConnectFailure?.call();
            return false;
          }
        },
      );

  Future<List<XmppEndpoint>> _resolveEndpointsSingleFlight(
    String domain, {
    required String? host,
    required int? port,
    required XmppEndpointSecurity explicitEndpointSecurity,
  }) {
    final pending = _endpointResolution;
    if (pending != null &&
        !pending.settled.isCompleted &&
        pending.domain == domain &&
        pending.host == host &&
        pending.port == port &&
        pending.security == explicitEndpointSecurity) {
      return pending.result;
    }

    final result = resolveXmppEndpoints(
      domain,
      host: host,
      port: port,
      explicitEndpointSecurity: explicitEndpointSecurity,
    );
    final settled = Completer<void>();
    result.then<void>(
      (_) => settled.complete(),
      onError: (Object _, StackTrace _) {
        settled.complete();
      },
    );
    _endpointResolution = (
      domain: domain,
      host: host,
      port: port,
      security: explicitEndpointSecurity,
      result: result,
      settled: settled,
    );
    return result;
  }

  Future<bool> connectToResolvedEndpoints(
    String domain,
    List<XmppEndpoint> endpoints, {
    Duration timeout = _connectOperationTimeout,
  }) => _trackConnectInvocation(
    startsConnection: true,
    run: (generation) {
      acceptConnectedEndpoint();
      return _connectToResolvedEndpoints(
        domain,
        endpoints,
        timeout: timeout,
        generation: generation,
      );
    },
  );

  Future<bool> _connectToResolvedEndpoints(
    String domain,
    List<XmppEndpoint> endpoints, {
    required Duration timeout,
    required int generation,
  }) async {
    if (!_connectInvocationIsCurrent(generation)) return false;
    late final String referenceDomain;
    try {
      referenceDomain = xmppDomainToAscii(domain);
    } on FormatException catch (error) {
      if (!_connectInvocationIsCurrent(generation)) return false;
      _log.warning('Invalid XMPP domain: $error');
      await _onConnectFailure?.call();
      return false;
    }
    _cancelConnectOperation();
    if (timeout <= Duration.zero) {
      await _onConnectFailure?.call();
      return false;
    }
    final operation = _XmppConnectOperation(timeout);
    _connectOperation = operation;
    var tlsFailed = false;
    SocketException? lastSocketError;
    for (
      var endpointIndex = 0;
      endpointIndex < endpoints.length;
      endpointIndex += 1
    ) {
      final endpoint = endpoints[endpointIndex];
      _log.fine(
        'Connecting to an XMPP ${endpoint.security.wireName} endpoint.',
      );
      final attempt = await _endpointConnect(
        referenceDomain,
        endpoint,
        operation,
      );
      if (!_connectInvocationIsCurrent(generation)) return false;
      if (!operation.isActive &&
          attempt.result != _SocketConnectResult.connected) {
        break;
      }
      if (attempt.socketError case final socketError?) {
        lastSocketError = socketError;
      }
      switch (attempt.result) {
        case _SocketConnectResult.connected:
          _activeEndpointAttempt = (
            domain: referenceDomain,
            remaining: List<XmppEndpoint>.unmodifiable(
              endpoints.skip(endpointIndex + 1),
            ),
          );
          _retryEndpointCandidates = null;
          _setupStreams();
          return true;
        case _SocketConnectResult.tlsFailed:
          tlsFailed = true;
        case _SocketConnectResult.superseded:
          return false;
        case _SocketConnectResult.failed:
          continue;
      }
    }

    if (!_connectInvocationIsCurrent(generation)) return false;
    operation.cancel();
    if (identical(_connectOperation, operation)) {
      _connectOperation = null;
    }

    if (tlsFailed) {
      _addSocketEvent(mox_tcp.XmppSocketTLSFailedEvent());
    }
    if (lastSocketError case final socketError?) {
      _onConnectError?.call(socketError);
    }
    _log.warning(
      endpoints.isEmpty
          ? 'XMPP service is explicitly unavailable for this domain.'
          : 'All discovered XMPP endpoints failed.',
    );
    await _onConnectFailure?.call();
    return false;
  }

  void _setupStreams() {
    if (_streamsClosed) {
      _log.warning('Ignoring stream setup because the wrapper is closed.');
      return;
    }
    final socket = _socket;
    if (socket == null) {
      _log.severe('Failed to setup streams as _socket is null');
      return;
    }
    _xmlTokenCarry = '';
    _stanzaSizeGuard.reset();

    final StreamSubscription<dynamic>? priorSubscription = _socketSubscription;
    if (priorSubscription != null) {
      _cancelSocketSubscription(priorSubscription);
    }

    var pendingReference = '';
    final incoming = utf8.decoder.bind(socket);
    _socketSubscription = incoming.listen(
      (data) {
        if (!identical(_socket, socket)) {
          return;
        }
        _recordIncomingTraffic();
        if (_containsForbiddenXml(data)) {
          _log.warning(_xmlForbiddenLog);
          _addSocketEvent(
            mox.XmppSocketErrorEvent(const FormatException(_xmlForbiddenError)),
          );
          _dropSocket(expectClosure: false);
          return;
        }
        final guardResult = _stanzaSizeGuard.evaluateChunk(data);
        if (guardResult != _XmppStanzaGuardResult.allowed) {
          switch (guardResult) {
            case _XmppStanzaGuardResult.oversize:
              _log.warning(
                'Blocked inbound stanza exceeding $maxXmppStanzaBytes bytes.',
              );
              _addSocketEvent(
                mox.XmppSocketErrorEvent(
                  const FormatException(_stanzaOversizeError),
                ),
              );
              break;
            case _XmppStanzaGuardResult.depthExceeded:
              _log.warning(
                'Blocked inbound stanza exceeding $maxXmppStanzaDepth depth.',
              );
              _addSocketEvent(
                mox.XmppSocketErrorEvent(
                  const FormatException(_stanzaDepthError),
                ),
              );
              break;
            case _XmppStanzaGuardResult.malformed:
              _log.warning('Blocked inbound stanza due to parse error.');
              _addSocketEvent(
                mox.XmppSocketErrorEvent(
                  const FormatException(_stanzaMalformedError),
                ),
              );
              break;
            case _XmppStanzaGuardResult.allowed:
              break;
          }
          _dropSocket(expectClosure: false);
          return;
        }
        final text = pendingReference + data;
        final boundary =
            _partialXmlReference.firstMatch(text)?.start ?? text.length;
        pendingReference = text.substring(boundary);
        if (boundary > 0) _addSocketData(text.substring(0, boundary));
      },
      onError: (Object error) {
        if (!identical(_socket, socket)) {
          return;
        }
        _log.severe(error.toString());
        _addSocketEvent(mox.XmppSocketErrorEvent(error));
        if (error is FormatException) _dropSocket(expectClosure: false);
      },
      onDone: () {
        if (!identical(_socket, socket)) {
          return;
        }
        _socketSubscription = null;
      },
    );

    _trackSocketDone(socket);
  }

  Future<void> _trackSocketDone(Socket socket) async {
    try {
      await socket.done;
      final expectedClosure = _expectedClosures.remove(socket);
      if (!identical(_socket, socket)) {
        return;
      }
      if (expectedClosure) {
        _addSocketEvent(mox.XmppSocketClosureEvent(true));
        return;
      }
      _markSocketClosed(socket);
      _addSocketEvent(mox.XmppSocketClosureEvent(false));
    } on Exception catch (error, stackTrace) {
      final expectedClosure = _expectedClosures.remove(socket);
      if (!identical(_socket, socket)) {
        return;
      }
      if (expectedClosure) {
        _addSocketEvent(mox.XmppSocketClosureEvent(true));
        return;
      }
      _log.fine(_socketClosedWithErrorLog, error, stackTrace);
      _addSocketEvent(mox.XmppSocketErrorEvent(error));
      _markSocketClosed(socket);
      _addSocketEvent(mox.XmppSocketClosureEvent(false));
    }
  }

  bool _containsForbiddenXml(String data) {
    final combined = (_xmlTokenCarry + data).toLowerCase();
    final hasForbidden =
        combined.contains(_xmlDoctypeToken) ||
        combined.contains(_xmlEntityToken);
    if (combined.length <= _xmlTokenCarryLength) {
      _xmlTokenCarry = combined;
    } else {
      _xmlTokenCarry = combined.substring(
        combined.length - _xmlTokenCarryLength,
      );
    }
    return hasForbidden;
  }

  @override
  Future<bool> secure(String domain) => _trackConnectInvocation(
    startsConnection: false,
    run: (generation) => _secureConnection(domain, generation),
  );

  Future<bool> _secureConnection(String domain, int generation) async {
    if (!_connectInvocationIsCurrent(generation)) return false;
    if (_secure) {
      _log.warning('Connection is already marked as secure. Doing nothing');
      return true;
    }

    final socket = _socket;
    if (socket == null) {
      _log.severe('Failed to secure socket since _socket is null');
      return false;
    }

    late final String referenceDomain;
    try {
      referenceDomain = xmppDomainToAscii(domain);
    } on FormatException catch (error) {
      _log.severe('Failed to prepare the XMPP TLS identity: $error');
      return false;
    }
    final operation =
        _connectOperation ?? _XmppConnectOperation(_connectOperationTimeout);
    _connectOperation = operation;

    try {
      _expectedClosures.add(socket);
      final securedSocket = await _secureXmppSocket(
        socket,
        referenceDomain,
        operation,
      );
      if (!_connectInvocationIsCurrent(generation)) {
        _destroySocketQuietly(securedSocket);
        operation.cancel();
        if (identical(_connectOperation, operation)) {
          _connectOperation = null;
        }
        return false;
      }
      if (!operation.isActive || !identical(_socket, socket)) {
        _destroySocketQuietly(securedSocket);
        operation.cancel();
        if (identical(_connectOperation, operation)) {
          _connectOperation = null;
        }
        if (identical(_socket, socket)) {
          _dropSocket(expectClosure: false);
        }
        return false;
      }
      _socket = securedSocket;

      _secure = true;
      operation.complete();
      _connectOperation = null;
      _setupStreams();
      return true;
    } on Exception catch (error) {
      if (!_connectInvocationIsCurrent(generation)) return false;
      _log.severe('Failed to secure socket: $error');
      if (error is HandshakeException && identical(_socket, socket)) {
        _addSocketEvent(mox_tcp.XmppSocketTLSFailedEvent());
      }
      if (identical(_socket, socket)) {
        _dropSocket(expectClosure: false);
      }
      return false;
    }
  }

  Future<void> quiesceConnect() async {
    _connectLifecycle = _XmppSocketConnectLifecycle.quiesced;
    acceptConnectedEndpoint();
    await _shutdownSocket();
    while (true) {
      _connectGeneration += 1;
      _cancelConnectOperation();
      final pending = _connectInvocations
          .map((invocation) => invocation.future)
          .toList(growable: false);
      if (pending.isEmpty) return;
      await Future.wait(pending);
    }
  }

  @override
  void close() {
    _cancelConnectOperation();
    final socket = _socket;
    if (socket == null) {
      _log.warning('Failed to close socket since _socket is null');
      return;
    }

    try {
      _expectedClosures.add(socket);
      socket.close();
    } catch (error) {
      _log.warning('Closing socket threw exception: $error');
    }
    _markSocketClosed(socket);
  }

  Future<void> closeStreams() async {
    if (_streamsClosed) return;

    await quiesceConnect();
    _streamsClosed = true;
    await _shutdownSocket();
    await _dataStream.close();
    await _eventStream.close();
  }

  @override
  void write(String data) {
    XmppReconnectionPolicy.completeCurrentReconnectDispatch();
    if (_connectLifecycle == _XmppSocketConnectLifecycle.quiesced) {
      return;
    }
    final socket = _socket;
    if (socket == null) {
      _log.severe('Failed to write to socket as _socket is null');
      return;
    }

    _recordOutgoingTraffic();
    try {
      socket.write(data);
    } on Exception catch (error) {
      _log.severe(error);
      _addSocketEvent(mox.XmppSocketErrorEvent(error));
    }
  }

  @override
  Stream<String> getDataStream() => _dataStream.stream.asBroadcastStream();

  @override
  Stream<mox.XmppSocketEvent> getEventStream() =>
      _eventStream.stream.asBroadcastStream();

  @override
  void prepareDisconnect() {
    _dropSocket(expectClosure: true);
  }

  void _addSocketData(String data) {
    if (_streamsClosed) {
      return;
    }
    _dataStream.add(data);
  }

  void _addSocketEvent(mox.XmppSocketEvent event) {
    if (_streamsClosed) {
      return;
    }
    _eventStream.add(event);
  }

  void _dropSocket({required bool expectClosure}) {
    _cancelConnectOperation();
    final socket = _socket;
    if (socket == null) return;
    if (expectClosure) {
      _expectedClosures.add(socket);
    }
    _socket = null;
    _secure = false;
    final subscription = _socketSubscription;
    _socketSubscription = null;
    if (subscription != null) {
      _cancelSocketSubscription(subscription);
    }
    try {
      socket.destroy();
    } catch (error) {
      _log.warning('Closing socket threw exception: $error');
    }
  }

  Future<void> _shutdownSocket() async {
    _cancelConnectOperation();
    final socket = _socket;
    _socket = null;
    _secure = false;

    final subscription = _socketSubscription;
    _socketSubscription = null;
    if (subscription != null) {
      try {
        await subscription.cancel();
      } catch (error, stackTrace) {
        _log.fine(_socketCancelFailedLog, error, stackTrace);
      }
    }

    if (socket == null) {
      return;
    }

    try {
      socket.destroy();
    } catch (error) {
      _log.warning('Closing socket threw exception: $error');
    }
  }

  void _cancelSocketSubscription(StreamSubscription<dynamic>? subscription) {
    if (subscription == null) return;
    fireAndForget(() async {
      try {
        await subscription.cancel();
      } catch (error, stackTrace) {
        _log.fine(_socketCancelFailedLog, error, stackTrace);
      }
    }, operationName: _cancelSocketSubscriptionOperationName);
  }

  void _markSocketClosed(Socket socket) {
    if (!identical(_socket, socket)) {
      return;
    }
    _socket = null;
    _secure = false;
    _socketSubscription = null;
    _cancelConnectOperation();
  }

  void _cancelConnectOperation() {
    _connectOperation?.cancel();
    _connectOperation = null;
  }

  Future<bool> _trackConnectInvocation({
    required bool startsConnection,
    required Future<bool> Function(int generation) run,
  }) async {
    if (_connectLifecycle == _XmppSocketConnectLifecycle.quiesced) {
      return false;
    }
    if (startsConnection) {
      _connectGeneration += 1;
      _cancelConnectOperation();
    }
    final generation = _connectGeneration;
    final completion = Completer<void>();
    _connectInvocations.add(completion);
    try {
      return await run(generation);
    } finally {
      _connectInvocations.remove(completion);
      completion.complete();
    }
  }

  bool _connectInvocationIsCurrent(int generation) =>
      _connectLifecycle == _XmppSocketConnectLifecycle.accepting &&
      generation == _connectGeneration;

  List<XmppEndpoint>? _takeRetryEndpointCandidates(String domain) {
    final retry = _retryEndpointCandidates;
    acceptConnectedEndpoint();
    if (retry == null || retry.domain != domain) return null;
    return retry.endpoints;
  }
}

class SessionStreamManagementManager extends mox.StreamManagementManager {
  SessionStreamManagementManager()
    : super(ackTimeout: XmppStreamManagementManager.ackTimeoutDuration);

  @override
  bool shouldTriggerAckedEvent(mox.Stanza stanza) {
    return stanza.tag == 'message' &&
        stanza.id != null &&
        (stanza.firstTag('body') != null ||
            stanza.firstTag('x', xmlns: mox.oobDataXmlns) != null ||
            stanza.firstTag('file-sharing', xmlns: mox.sfsXmlns) != null ||
            stanza.firstTag(
                  'file-upload',
                  xmlns: mox.fileUploadNotificationXmlns,
                ) !=
                null ||
            stanza.firstTag('encrypted', xmlns: mox.omemoXmlns) != null ||
            stanza.firstTag('encrypted', xmlns: LegacyOmemoCodec.namespace) !=
                null);
  }

  @override
  List<mox.StanzaHandler> getIncomingPreStanzaHandlers() => super
      .getIncomingPreStanzaHandlers()
      .map(
        (handler) => mox.StanzaHandler(
          tagXmlns: handler.tagXmlns,
          tagName: handler.tagName,
          priority: handler.priority,
          stanzaTag: handler.stanzaTag,
          xmlns: handler.xmlns,
          callback: (stanza, state) {
            if (state.extensions.get<mox.MAMContextData>()?.isFromMAM ??
                false) {
              return Future<mox.StanzaHandlerData>.value(state);
            }
            return handler.callback(stanza, state);
          },
        ),
      )
      .toList(growable: false);
  @override
  List<mox.StanzaHandler> getOutgoingPostStanzaHandlers() => super
      .getOutgoingPostStanzaHandlers()
      .map(
        (handler) => mox.StanzaHandler(
          tagXmlns: handler.tagXmlns,
          tagName: handler.tagName,
          priority: handler.priority,
          stanzaTag: handler.stanzaTag,
          xmlns: handler.xmlns,
          callback: (stanza, state) => handler.callback(
            state.extensions
                    .get<LegacyOmemoTransmissionData>()
                    ?.transmittedStanza ??
                stanza,
            state,
          ),
        ),
      )
      .toList(growable: false);
}

class XmppStreamManagementManager extends SessionStreamManagementManager
    implements mox.CarbonsSessionStore {
  XmppStreamManagementManager({required this.owner});

  static const ackTimeoutDuration = Duration(minutes: 2);

  final XmppService owner;
  final _log = Logger('XmppStreamManagementManager');

  static const keyPrefix = 'stream_management';
  final clientToServerCountKey = XmppStateStore.registerKey('${keyPrefix}_c2s');
  final serverToClientCountKey = XmppStateStore.registerKey('${keyPrefix}_s2c');
  final streamResumptionIDKey = XmppStateStore.registerKey(
    '${keyPrefix}_resID',
  );
  final streamResumptionLocationKey = XmppStateStore.registerKey(
    '${keyPrefix}_resLoc',
  );
  final streamResumptionEndpointSecurityKey = XmppStateStore.registerKey(
    '${keyPrefix}_resSecurity',
  );
  static final _carbonsSessionKey = XmppStateStore.registerKey(
    '${keyPrefix}_carbons',
  );

  String? _accountForStream(mox.JID account, String streamId) {
    if (!account.isBare() ||
        streamId.isEmpty ||
        state.streamResumptionId != streamId ||
        !identical(
          owner._connection.getManager<XmppStreamManagementManager>(),
          this,
        )) {
      return null;
    }
    final accountJid = validatedBareAddress(account.toString())?.toLowerCase();
    return accountJid == owner.myJid ? accountJid : null;
  }

  @override
  Future<bool> loadCarbonsEnabled(mox.JID account, String streamId) async {
    try {
      return await owner._dbOpReturning<XmppStateStore, bool>((ss) {
        final accountJid = _accountForStream(account, streamId);
        if (accountJid == null) return false;
        return switch (ss.read(key: _carbonsSessionKey)) {
          {'account': final String jid, 'stream': final String id} =>
            jid == accountJid && id == streamId,
          _ => false,
        };
      });
    } on XmppAbortedException {
      return false;
    } on XmppUnknownException catch (error, stackTrace) {
      _log.warning(
        'Unable to load carbons state for resumption.',
        error,
        stackTrace,
      );
      return false;
    }
  }

  @override
  Future<void> saveCarbonsEnabled(
    mox.JID account,
    String streamId, {
    required bool enabled,
  }) async {
    try {
      await owner._dbOp<XmppStateStore>((ss) async {
        final accountJid = _accountForStream(account, streamId);
        if (accountJid == null) return;
        final saved = enabled
            ? await ss.write(
                key: _carbonsSessionKey,
                value: {'account': accountJid, 'stream': streamId},
              )
            : await ss.delete(key: _carbonsSessionKey);
        if (!saved) {
          _log.warning('Unable to persist carbons state for resumption.');
        }
      });
    } on XmppUnknownException catch (error, stackTrace) {
      _log.warning(
        'Unable to persist carbons state for resumption.',
        error,
        stackTrace,
      );
    }
  }

  Future<void> clearPersistedState() async {
    await owner._dbOp<XmppStateStore>((ss) async {
      await ss.delete(key: clientToServerCountKey);
      await ss.delete(key: serverToClientCountKey);
      await ss.delete(key: streamResumptionIDKey);
      await ss.delete(key: streamResumptionLocationKey);
      await ss.delete(key: streamResumptionEndpointSecurityKey);
      await ss.delete(key: _carbonsSessionKey);
      owner._connection.socketWrapper.restoreConnectedEndpointSecurity(null);
    }, awaitDatabase: true);
  }

  @override
  Future<void> commitState() async {
    await owner._dbOp<XmppStateStore>((ss) async {
      _log.fine('Saving c2s: ${state.c2s}...');
      await ss.write(key: clientToServerCountKey, value: state.c2s);
      _log.fine('Saving s2c: ${state.s2c}...');
      await ss.write(key: serverToClientCountKey, value: state.s2c);
      final resumptionId = state.streamResumptionId;
      if (resumptionId != null) {
        await ss.write(key: streamResumptionIDKey, value: resumptionId);
      } else {
        await ss.delete(key: streamResumptionIDKey);
        await ss.delete(key: _carbonsSessionKey);
      }
      final resumptionLocation = state.streamResumptionLocation;
      final endpointSecurity =
          owner._connection.socketWrapper.connectedEndpointSecurity;
      if (resumptionLocation != null && endpointSecurity != null) {
        await ss.write(
          key: streamResumptionLocationKey,
          value: resumptionLocation,
        );
        await ss.write(
          key: streamResumptionEndpointSecurityKey,
          value: endpointSecurity.wireName,
        );
      } else {
        await ss.delete(key: streamResumptionLocationKey);
        await ss.delete(key: streamResumptionEndpointSecurityKey);
      }
    });
  }

  @override
  Future<void> loadState() async {
    await owner._dbOp<XmppStateStore>((ss) async {
      var newState = state;
      if (ss.read(key: clientToServerCountKey) case int c2s) {
        _log.fine('Loading c2s: ${state.c2s}...');
        newState = newState.copyWith(c2s: c2s);
      }
      if (ss.read(key: serverToClientCountKey) case int s2c) {
        _log.fine('Loading s2c: ${state.s2c}...');
        newState = newState.copyWith(s2c: s2c);
      }
      if (ss.read(key: streamResumptionIDKey) case String resID) {
        newState = newState.copyWith(streamResumptionId: resID);
      }
      final resumptionLocation = ss.read(key: streamResumptionLocationKey);
      final endpointSecurityName = ss.read(
        key: streamResumptionEndpointSecurityKey,
      );
      final endpointSecurity = switch (endpointSecurityName) {
        'startTls' => XmppEndpointSecurity.startTls,
        'directTls' => XmppEndpointSecurity.directTls,
        _ => null,
      };
      if (resumptionLocation case final String location
          when location.isNotEmpty && endpointSecurity != null) {
        newState = newState.copyWith(streamResumptionLocation: location);
        owner._connection.socketWrapper.restoreConnectedEndpointSecurity(
          endpointSecurity,
        );
      } else {
        await ss.delete(key: streamResumptionLocationKey);
        await ss.delete(key: streamResumptionEndpointSecurityKey);
        owner._connection.socketWrapper.restoreConnectedEndpointSecurity(null);
      }

      await setState(newState);
    });
  }

  Future<bool> hasPersistedState() async {
    return owner._dbOpReturning<XmppStateStore, bool>(
      (ss) async => ss.read(key: streamResumptionIDKey) != null,
    );
  }

  @override
  Future<void> onXmppEvent(mox.XmppEvent event) async {
    if (event is mox.StreamResumedEvent &&
        getUnackedStanzaCount() == 0 &&
        event.h != state.c2s) {
      await setState(state.copyWith(c2s: event.h));
    }
    await super.onXmppEvent(event);
  }
}

class SaslScramNegotiator extends mox.SaslScramNegotiator {
  SaslScramNegotiator({this.preHashed = false})
    : super(10, '', '', mox.ScramHashType.sha512);

  final bool preHashed;

  @override
  bool matchesFeature(List<mox.XMLNode> features) {
    if (!super.matchesFeature(features)) {
      return false;
    }
    return attributes.getSocket().isSecure();
  }

  String? get saltedPassword =>
      _saltedPassword != null ? base64Encode(_saltedPassword!) : null;
  List<int>? _saltedPassword;

  @override
  Future<List<int>> calculateSaltedPassword(String salt, int iterations) async {
    return _saltedPassword = preHashed
        ? base64Decode(attributes.getConnectionSettings().password)
        : await super.calculateSaltedPassword(salt, iterations);
  }

  @override
  Future<moxlib.Result<mox.NegotiatorState, mox.NegotiatorError>> negotiate(
    mox.XMLNode nonza,
  ) async {
    return _makeSaslFailuresNonRecoverable(await super.negotiate(nonza));
  }
}

class AxiSasl2Negotiator extends mox.Sasl2Negotiator {
  AxiSasl2Negotiator() : super();

  @override
  Future<moxlib.Result<mox.NegotiatorState, mox.NegotiatorError>> negotiate(
    mox.XMLNode nonza,
  ) async {
    return _makeSaslFailuresNonRecoverable(await super.negotiate(nonza));
  }
}

moxlib.Result<mox.NegotiatorState, mox.NegotiatorError>
_makeSaslFailuresNonRecoverable(
  moxlib.Result<mox.NegotiatorState, mox.NegotiatorError> result,
) {
  if (!result.isType<mox.SaslError>()) {
    return result;
  }
  return moxlib.Result(_NonRecoverableSaslError(result.get<mox.SaslError>()));
}

class _NonRecoverableSaslError extends mox.SaslError {
  _NonRecoverableSaslError(this.inner);

  final mox.SaslError inner;

  @override
  bool isRecoverable() => false;

  @override
  String toString() => inner.toString();
}
