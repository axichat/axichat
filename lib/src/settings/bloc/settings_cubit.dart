// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io' show FileSystemException, Platform;

import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/common/capability.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/legal_urls.dart';
import 'package:axichat/src/common/request_status.dart';
import 'package:axichat/src/authentication/bloc/email_provisioning_client.dart'
    as provisioning;
import 'package:axichat/src/common/display_time_zone.dart';
import 'package:axichat/src/email/service/delta_chat_exception.dart';
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/util/email_header_safety.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/settings/app_icon_service.dart';
import 'package:axichat/src/settings/app_language.dart';
import 'package:axichat/src/storage/credential_store.dart';
import 'package:axichat/src/storage/saved_login_store.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:ffi/ffi.dart' show using;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

part 'settings_cubit.freezed.dart';
part 'settings_cubit.g.dart';
part 'settings_state.dart';

final class _SenderNameSave {
  ({String? name})? pending;
}

class SettingsCubit extends HydratedCubit<SettingsState> {
  SettingsCubit({
    XmppService? xmppService,
    Capability? capability,
    CredentialStore? credentialStore,
    http.Client? httpClient,
    provisioning.EmailProvisioningClient? recoveryClient,
    AppIconService? appIconService,
    DateTime Function()? now,
    int? Function()? donationClock,
  }) : _xmppService = xmppService,
       _capability = capability,
       _credentialStore = credentialStore,
       _appIconService = appIconService ?? AppIconService(),
       _now = now ?? DateTime.now,
       _donationClock = donationClock ?? _awakeMilliseconds,
       _recoveryClient =
           recoveryClient ??
           provisioning.EmailProvisioningClient.fromEnvironment(
             httpClient: httpClient,
           ),
       _ownsRecoveryClient = recoveryClient == null,
       _bootstrapState = _initialStateFor(capability),
       super(_initialStateFor(capability)) {
    _initialStoredLoginJid = _readStoredLoginJid();
    _applySettingsSideEffects(state);
    _feedbackPromptLifecycleListener = AppLifecycleListener(
      onResume: _refreshFeedbackPromptSchedule,
      onShow: _refreshFeedbackPromptSchedule,
      onRestart: _refreshFeedbackPromptSchedule,
    );
  }

  static const int _settingsEnvelopeVersion = 3;
  static const String _settingsEnvelopeVersionKey = 'version';
  static const String _settingsEnvelopeBootstrapKey = 'bootstrap';
  static const String _settingsEnvelopeAccountsKey = 'accounts';
  static const String _settingsEnvelopeAppearanceMigrationKey =
      'device_appearance_migration_pending';
  static const String _settingsEnvelopeCalendarViewMigrationKey =
      'device_calendar_view_migration_pending';
  static const _recipientDeliveryModeKey = 'recipient_delivery_mode';
  static const _conversationDeliveryModesKey = 'conversation_delivery_modes';
  RecipientDeliveryMode? _recipientDeliveryMode;
  final _conversationDeliveryModes =
      <String, Map<String, RecipientDeliveryMode>>{};

  RecipientDeliveryMode? get recipientDeliveryMode => _recipientDeliveryMode;

  Future<void> rememberRecipientDeliveryMode(RecipientDeliveryMode mode) async {
    if (_recipientDeliveryMode == mode) return;
    _recipientDeliveryMode = mode;
    await _persistHydratedEnvelope();
  }

  RecipientDeliveryMode? conversationDeliveryMode(String chatId) {
    final accountKey = _accountKeyForJid(_xmppService?.myJid);
    if (accountKey == null) return null;
    return _conversationDeliveryModes[accountKey]?[chatId];
  }

  Future<void> rememberConversationDeliveryMode(
    String chatId,
    RecipientDeliveryMode mode,
  ) async {
    final accountKey = _accountKeyForJid(_xmppService?.myJid);
    if (accountKey == null || chatId.isEmpty) return;
    final modes = _conversationDeliveryModes.putIfAbsent(accountKey, () => {});
    if (modes[chatId] == mode) return;
    modes[chatId] = mode;
    await _persistHydratedEnvelope();
  }

  static const String _themeModeJsonKey = 'theme_mode';
  static const String _shadColorJsonKey = 'shad_color';
  static const String _desktopPrimaryPaneFractionJsonKey =
      'desktop_primary_pane_fraction';
  static const String _endpointConfigJsonKey = 'endpoint_config';
  static const String _appIconStyleJsonKey = 'app_icon_style';
  static const String _hideCompletedScheduledJsonKey =
      'hide_completed_scheduled';
  static const String _hideCompletedUnscheduledJsonKey =
      'hide_completed_unscheduled';
  static const String _hideCompletedRemindersJsonKey =
      'hide_completed_reminders';
  static const String _hideCompletedCriticalPathsJsonKey =
      'hide_completed_critical_paths';
  static const String _calendarTaskListSortModeJsonKey =
      'calendar_task_list_sort_mode';
  static const String _storedLoginJidKeyName = 'jid';
  static const Duration _feedbackPromptInitialDelay = Duration(days: 7);
  static const Duration _feedbackPromptSnoozeDelay = Duration(days: 7);

  static const _donationDelay = Duration(hours: 7);
  static const _donationCheckpointInterval = Duration(minutes: 5);
  static const _donationTimeKey = 'donation_foreground_milliseconds';

  static final _uptime = Stopwatch()..start();
  static final _queryUnbiasedInterruptTime =
      ffi.DynamicLibrary.open('kernel32.dll').lookupFunction<
        ffi.Int32 Function(ffi.Pointer<ffi.Uint64>),
        int Function(ffi.Pointer<ffi.Uint64>)
      >('QueryUnbiasedInterruptTime');

  static int? _awakeMilliseconds() {
    if (!Platform.isWindows) return _uptime.elapsedMilliseconds;
    return using((arena) {
      final ticks = arena<ffi.Uint64>();
      if (_queryUnbiasedInterruptTime(ticks) == 0) return null;
      return ticks.value ~/ 10000;
    });
  }

  final int? Function() _donationClock;
  int? _donationStartedAt;
  bool _donationForeground = false;
  String? _donationAccountKey;
  Timer? _donationCheckpoint;
  final _pendingDonationHides = <String, Future<bool>>{};

  final XmppService? _xmppService;
  final Capability? _capability;
  final CredentialStore? _credentialStore;
  final AppIconService _appIconService;
  final DateTime Function() _now;
  final provisioning.EmailProvisioningClient _recoveryClient;
  final bool _ownsRecoveryClient;
  EmailService? _emailService;
  late final Future<String?> _initialStoredLoginJid;
  late final AppLifecycleListener _feedbackPromptLifecycleListener;
  final Logger _log = Logger('SettingsCubit');
  StreamSubscription<void>? _settingsSyncSubscription;
  final _failedSettingValues = <String, dynamic>{};
  final Map<GlobalSettingId, Future<void>> _pendingSettingsWrites = {};
  final Completer<void> _settingsWritesDetached = Completer<void>();
  StreamSubscription<void>? _emailReadySubscription;
  final _emailSenderNameApplications = AsyncQueue();
  _SenderNameSave? _senderNameSave;
  Timer? _feedbackPromptTimer;
  final RegisteredCredentialKey _storedLoginJidKey =
      CredentialStore.registerKey(_storedLoginJidKeyName);
  final RegisteredCredentialKey _backgroundMessagingPreferencesKey =
      CredentialStore.registerKey('background_messaging_by_address_v1');
  final RegisteredCredentialKey _emailWebViewTipShownKey =
      CredentialStore.registerKey('email_webview_tip_shown_by_address_v1');
  final RegisteredCredentialKey _calendarTaskDragTipShownKey =
      CredentialStore.registerKey('calendar_task_drag_tip_shown_by_address_v1');
  final RegisteredCredentialKey _recoveryWelcomeDismissedKey =
      CredentialStore.registerKey('recovery_welcome_dismissed_by_address_v1');
  SettingsState _bootstrapState;
  String? _visibleAccountKey;
  final Map<String, Map<String, dynamic>> _accountSettingsJsonByKey =
      <String, Map<String, dynamic>>{};
  Map<String, dynamic>? _legacyAccountSettingsJson;
  var _deviceAppearanceMigrationPending = false;
  var _deviceCalendarViewMigrationPending = false;
  bool get canBackgroundMessaging =>
      _capability?.canBackgroundMessaging ?? false;

  bool get canForegroundService => _capability?.canForegroundService ?? false;

  bool get canChangeAppIcon => _appIconService.isSupported;

  bool get _defaultBackgroundMessagingEnabled =>
      _capability?.defaultsBackgroundMessagingEnabled ?? false;

  void attachEmailService(EmailService emailService) {
    _emailService = emailService;
    _emailReadySubscription = emailService.readyTransitionStream
        .asyncMap((_) async {
          await _applyEmailSenderDisplayName(state.emailSenderDisplayName);
        })
        .listen(null);
  }

  static SettingsState _initialStateFor(Capability? capability) {
    return SettingsState(
      backgroundMessagingEnabled:
          capability?.defaultsBackgroundMessagingEnabled ?? false,
    );
  }

  Future<void> updateLanguage(AppLanguage language) async {
    await _emitLocalSettingsState(
      state.copyWith(language: language),
      changedSettingIds: const {GlobalSettingId.language},
    );
  }

  Future<void> updateThemeMode(ThemeMode? themeMode) async {
    if (themeMode == null) return;
    await _emitLocalSettingsState(
      state.copyWith(themeMode: themeMode),
      changedSettingIds: const {GlobalSettingId.themeMode},
    );
  }

  Future<void> updateColorScheme(ShadColor? shadColor) async {
    if (shadColor == null) return;
    await _emitLocalSettingsState(
      state.copyWith(shadColor: shadColor),
      changedSettingIds: const {GlobalSettingId.colorScheme},
    );
  }

  Future<void> updateDesktopPrimaryPaneFraction(double fraction) async {
    await _emitLocalSettingsState(
      state.copyWith(
        desktopPrimaryPaneFraction: fraction.clamp(0.0, 1.0).toDouble(),
      ),
      changedSettingIds: const {GlobalSettingId.desktopLayout},
    );
  }

  Future<void> updateAppIconStyle(AppIconStyle? appIconStyle) async {
    if (appIconStyle == null ||
        appIconStyle == state.appIconStyle ||
        !canChangeAppIcon ||
        state.isGlobalSettingLoading(GlobalSettingId.appIcon)) {
      return;
    }
    final previousStyle = state.appIconStyle;
    await _emitLocalSettingsState(
      state.copyWith(
        appIconStyle: appIconStyle,
        globalSettingStatuses: Map<GlobalSettingId, RequestStatus>.unmodifiable(
          Map<GlobalSettingId, RequestStatus>.from(state.globalSettingStatuses)
            ..[GlobalSettingId.appIcon] = RequestStatus.loading,
        ),
      ),
      changedSettingIds: const {GlobalSettingId.appIcon},
    );
    try {
      await _appIconService.setStyle(appIconStyle);
      emit(
        state.copyWith(
          globalSettingStatuses:
              Map<GlobalSettingId, RequestStatus>.unmodifiable(
                Map<GlobalSettingId, RequestStatus>.from(
                  state.globalSettingStatuses,
                )..remove(GlobalSettingId.appIcon),
              ),
        ),
      );
    } on PlatformException {
      await _emitLocalSettingsState(
        state.copyWith(
          appIconStyle: previousStyle,
          globalSettingStatuses:
              Map<GlobalSettingId, RequestStatus>.unmodifiable(
                Map<GlobalSettingId, RequestStatus>.from(
                  state.globalSettingStatuses,
                )..[GlobalSettingId.appIcon] = RequestStatus.failure,
              ),
        ),
        changedSettingIds: const {GlobalSettingId.appIcon},
      );
    }
  }

  Future<void> reconcileAppIconStyle() async {
    if (!canChangeAppIcon ||
        state.isGlobalSettingLoading(GlobalSettingId.appIcon)) {
      return;
    }
    final desiredStyle = state.appIconStyle;
    await _emitLocalSettingsState(
      state.copyWith(
        globalSettingStatuses: Map<GlobalSettingId, RequestStatus>.unmodifiable(
          Map<GlobalSettingId, RequestStatus>.from(state.globalSettingStatuses)
            ..[GlobalSettingId.appIcon] = RequestStatus.loading,
        ),
      ),
      changedSettingIds: const {GlobalSettingId.appIcon},
    );
    try {
      await _appIconService.setStyle(desiredStyle);
      final platformStyle = await _appIconService.getStyle();
      await _emitLocalSettingsState(
        state.copyWith(
          appIconStyle: platformStyle,
          globalSettingStatuses:
              Map<GlobalSettingId, RequestStatus>.unmodifiable(
                Map<GlobalSettingId, RequestStatus>.from(
                  state.globalSettingStatuses,
                )..remove(GlobalSettingId.appIcon),
              ),
        ),
        changedSettingIds: const {GlobalSettingId.appIcon},
      );
    } on PlatformException {
      emit(
        state.copyWith(
          globalSettingStatuses:
              Map<GlobalSettingId, RequestStatus>.unmodifiable(
                Map<GlobalSettingId, RequestStatus>.from(
                  state.globalSettingStatuses,
                )..remove(GlobalSettingId.appIcon),
              ),
        ),
      );
    }
  }

  void clearAppIconUpdateFailure() {
    if (state.globalSettingStatuses[GlobalSettingId.appIcon]?.isFailure !=
        true) {
      return;
    }
    emit(
      state.copyWith(
        globalSettingStatuses: Map<GlobalSettingId, RequestStatus>.unmodifiable(
          Map<GlobalSettingId, RequestStatus>.from(state.globalSettingStatuses)
            ..remove(GlobalSettingId.appIcon),
        ),
      ),
    );
  }

  Future<void> updateEndpointConfig(EndpointConfig config) async {
    config.validateForSubmission();
    await _emitLocalSettingsState(
      state.copyWith(endpointConfig: config),
      changedSettingIds: const {GlobalSettingId.endpointConfig},
    );
  }

  Future<void> resetEndpointConfig() async {
    await updateEndpointConfig(const EndpointConfig());
  }

  Future<void> setBackgroundMessaging(
    bool enabled, {
    String? accountJid,
  }) async {
    final principalJid = _normalizedAccountJid(_xmppService?.myJid);
    if (principalJid == null) return;
    if (accountJid != null && !sameBareAddress(accountJid, principalJid)) {
      throw StateError('Settings account must match the principal XMPP JID.');
    }
    await _emitLocalSettingsState(
      state.copyWith(backgroundMessagingEnabled: enabled),
      changedSettingIds: const {GlobalSettingId.backgroundMessaging},
    );
  }

  bool get hasSettingsAccount => _xmppService?.myJid != null;

  int _accountActivation = 0;

  Future<void> activateAccountSettings(String? accountJid) async {
    final activation = ++_accountActivation;
    _senderNameSave = null;
    final requestedAccountJid = _normalizedAccountJid(accountJid);
    final principalJid = _normalizedAccountJid(_xmppService?.myJid);
    if (requestedAccountJid != null &&
        (principalJid == null ||
            !sameBareAddress(requestedAccountJid, principalJid))) {
      throw StateError('Settings account must match the principal XMPP JID.');
    }
    _pauseDonationClock(clearAccount: true);
    if (activation != _accountActivation) return;
    await _settingsSyncSubscription?.cancel();
    if (activation != _accountActivation) return;
    _settingsSyncSubscription = null;
    _failedSettingValues.clear();
    _cancelFeedbackPromptTimer();
    if (requestedAccountJid == null) {
      _visibleAccountKey = null;
      final nextState = _bootstrapState.copyWith(feedbackPromptVisible: false);
      if (nextState != state) {
        emit(nextState);
      }
      _applySettingsSideEffects(nextState);
      return;
    }
    if (activation != _accountActivation ||
        !sameBareAddress(_xmppService?.myJid, principalJid)) {
      return;
    }
    final accountKey = _accountKeyForJid(principalJid)!;

    final storedJson = _accountSettingsJsonByKey[accountKey];
    var migratedAccountJson = storedJson;
    var hasStoredPendingPatch =
        storedJson?.containsKey('settings_sync_pending_patch') == true;
    var legacyConfirmed = hasStoredPendingPatch
        ? null
        : _legacyConfirmedSettingsFrom(storedJson);
    final hadPendingDeviceSettingsMigration =
        _deviceAppearanceMigrationPending ||
        _deviceCalendarViewMigrationPending;
    if (_deviceAppearanceMigrationPending) {
      _migrateDeviceAppearanceFrom(storedJson);
    }
    if (_deviceCalendarViewMigrationPending) {
      _migrateDeviceCalendarViewFrom(storedJson);
    }
    var nextState = storedJson == null
        ? _newAccountSettingsState()
        : _accountStateFromJson(storedJson);
    if (storedJson == null) {
      final legacyAccountJson = await _legacyAccountSettingsJsonFor(
        principalJid,
      );
      if (activation != _accountActivation ||
          !sameBareAddress(_xmppService?.myJid, principalJid)) {
        return;
      }
      if (legacyAccountJson != null) {
        migratedAccountJson = legacyAccountJson;
        nextState = _accountStateFromJson(legacyAccountJson);
        hasStoredPendingPatch = legacyAccountJson.containsKey(
          'settings_sync_pending_patch',
        );
        legacyConfirmed = _legacyConfirmedSettingsFrom(legacyAccountJson);
      }
      final legacyBackgroundPreference =
          await _legacyBackgroundMessagingPreference(principalJid);
      if (activation != _accountActivation ||
          !sameBareAddress(_xmppService?.myJid, principalJid)) {
        return;
      }
      if (legacyBackgroundPreference != null) {
        nextState = nextState.copyWith(
          backgroundMessagingEnabled: legacyBackgroundPreference,
        );
      }
      final latestStoredJson = _accountSettingsJsonByKey[accountKey];
      if (latestStoredJson != null) {
        migratedAccountJson = latestStoredJson;
        nextState = _accountStateFromJson(latestStoredJson);
        hasStoredPendingPatch = latestStoredJson.containsKey(
          'settings_sync_pending_patch',
        );
        legacyConfirmed = hasStoredPendingPatch
            ? null
            : _legacyConfirmedSettingsFrom(latestStoredJson);
      }
    }
    if (!hasStoredPendingPatch && migratedAccountJson != null) {
      nextState = nextState.copyWith(
        settingsSyncPendingPatch: SettingsSyncState.pendingPatchFromLegacy(
          current: nextState.syncedSettingsJson,
          confirmed: legacyConfirmed,
        ),
      );
    }
    final access = await _savedLoginStore?.readAccess(requestedAccountJid);
    if (activation != _accountActivation ||
        _normalizedAccountJid(_xmppService?.myJid) != requestedAccountJid) {
      return;
    }
    nextState = nextState.copyWith(
      allowOfflineAccess: switch (access) {
        SavedLoginAccess.offline => true,
        SavedLoginAccess.online => false,
        SavedLoginAccess.unavailable || null => null,
      },
    );
    if (access == null || access == SavedLoginAccess.unavailable) {
      nextState = nextState.markGlobalSettingsFailed({
        GlobalSettingId.allowOfflineAccess,
      });
    }
    nextState = _feedbackPromptStateForNow(nextState);
    nextState = _withBootstrapDeviceSettings(nextState);
    _visibleAccountKey = accountKey;
    _donationAccountKey = accountKey;
    _accountSettingsJsonByKey[accountKey] = _accountJsonFromState(nextState);
    if (nextState != state) {
      emit(nextState);
    }
    _applySettingsSideEffects(nextState);
    _scheduleDonationCheckpoint();
    if (hadPendingDeviceSettingsMigration) {
      await _persistHydratedEnvelope();
    }
    if (activation != _accountActivation ||
        !sameBareAddress(_xmppService?.myJid, principalJid)) {
      return;
    }
    final latestAccountJson = _accountSettingsJsonByKey[accountKey];
    if (latestAccountJson == null) {
      return;
    }
    final latestAccountState = _accountStateFromJson(latestAccountJson);
    _scheduleFeedbackPrompt(state);
    final service = _xmppService;
    if (service != null) {
      _settingsSyncSubscription = service.settingsSyncUpdateStream
          .asyncMap(_handleRemoteSettingsSync)
          .listen(null);
      try {
        await service.seedSettingsSyncSnapshot(
          latestAccountState.syncedSettingsJson,
          pendingPatch: latestAccountState.settingsSyncPendingPatch,
        );
      } on XmppAbortedException {
        return;
      }
    }
    if (activation == _accountActivation &&
        sameBareAddress(_xmppService?.myJid, principalJid)) {
      await _applyEmailSenderDisplayName(state.emailSenderDisplayName);
    }
  }

  Future<void> clearAccountLocalData(String accountJid) async {
    final normalizedAccountJid = _normalizedAccountJid(accountJid);
    final accountKey = _accountKeyForJid(accountJid);
    if (normalizedAccountJid == null || accountKey == null) {
      return;
    }
    if (_donationAccountKey == accountKey) {
      _donationAccountKey = null;
      _donationCheckpoint?.cancel();
      _donationStartedAt = null;
    }
    _persistVisibleState(state);
    _accountSettingsJsonByKey.remove(accountKey);
    _conversationDeliveryModes.remove(accountKey);
    if (sameBareAddress(_xmppService?.myJid, normalizedAccountJid)) {
      await _settingsSyncSubscription?.cancel();
      _settingsSyncSubscription = null;
      _cancelFeedbackPromptTimer();
      _visibleAccountKey = null;
      final nextState = _bootstrapState.copyWith(feedbackPromptVisible: false);
      if (nextState != state) {
        emit(nextState);
      }
      _applySettingsSideEffects(nextState);
    }
    final savedLoginStore = _savedLoginStore;
    final savedLoginCleared =
        savedLoginStore != null &&
        await savedLoginStore.clearPrincipal(normalizedAccountJid);
    await _removeBackgroundMessagingPreference(normalizedAccountJid);
    await _removeDismissedAccount(
      key: _emailWebViewTipShownKey,
      accountJid: normalizedAccountJid,
    );
    await _removeDismissedAccount(
      key: _calendarTaskDragTipShownKey,
      accountJid: normalizedAccountJid,
    );
    await _removeDismissedAccount(
      key: _recoveryWelcomeDismissedKey,
      accountJid: normalizedAccountJid,
    );
    await _persistHydratedEnvelope();
    if (!savedLoginCleared) {
      throw PlatformException(code: 'saved_login_preferences_cleanup_failed');
    }
  }

  Future<bool> backgroundMessagingEnabledForAccount(String? accountJid) async {
    final accountKey = _accountKeyForJid(accountJid);
    if (accountKey == null) {
      return false;
    }
    final storedJson = _accountSettingsJsonByKey[accountKey];
    if (storedJson != null) {
      return _accountStateFromJson(storedJson).backgroundMessagingEnabled;
    }
    final legacyBackgroundPreference =
        await _legacyBackgroundMessagingPreference(accountJid);
    if (legacyBackgroundPreference != null) {
      return legacyBackgroundPreference;
    }
    final legacyAccountJson = await _matchingLegacyAccountSettingsJsonFor(
      accountJid,
    );
    if (legacyAccountJson != null) {
      return _accountStateFromJson(
        legacyAccountJson,
      ).backgroundMessagingEnabled;
    }
    return _defaultBackgroundMessagingEnabled;
  }

  Future<void> setChatNotificationsMuted(bool muted) async {
    await _emitLocalSettingsState(
      state.copyWith(chatNotificationsMuted: muted),
      changedSettingIds: const {GlobalSettingId.chatNotificationsMuted},
    );
  }

  Future<void> setEmailNotificationsMuted(bool muted) async {
    await _emitLocalSettingsState(
      state.copyWith(emailNotificationsMuted: muted),
      changedSettingIds: const {GlobalSettingId.emailNotificationsMuted},
    );
  }

  Future<void> setAllNotificationsMuted(bool muted) async {
    await _emitLocalSettingsState(
      state.copyWith(
        chatNotificationsMuted: muted,
        emailNotificationsMuted: muted,
      ),
      changedSettingIds: const {
        GlobalSettingId.chatNotificationsMuted,
        GlobalSettingId.emailNotificationsMuted,
      },
    );
  }

  Future<void> setNotificationPreviews(bool enabled) async {
    await _emitLocalSettingsState(
      state.copyWith(notificationPreviewsEnabled: enabled),
      changedSettingIds: const {GlobalSettingId.notificationPreviews},
    );
  }

  Future<void> setUnknownSenderPolicy(UnknownSenderPolicy policy) async {
    await _emitLocalSettingsState(
      state.copyWith(unknownSenderPolicy: policy),
      changedSettingIds: const {GlobalSettingId.unknownSenderPolicy},
    );
  }

  Future<void> setChatReadReceipts(bool enabled) async {
    await _emitLocalSettingsState(
      state.copyWith(chatReadReceipts: enabled),
      changedSettingIds: const {GlobalSettingId.chatReadReceipts},
    );
  }

  Future<void> setEmailReadReceipts(bool enabled) async {
    await _emitLocalSettingsState(
      state.copyWith(emailReadReceipts: enabled),
      changedSettingIds: const {GlobalSettingId.emailReadReceipts},
    );
  }

  Future<bool> updateEmailSenderDisplayName(String displayName) async {
    if (!isEmailSenderDisplayNameWithinLimit(displayName)) {
      throw ArgumentError.value(
        displayName,
        'displayName',
        'The email sender name exceeds $emailHeaderMaxBytes UTF-8 bytes.',
      );
    }
    final normalized = sanitizeEmailSenderDisplayName(displayName);
    if (normalized == null) {
      throw ArgumentError.value(
        displayName,
        'displayName',
        'Expected a non-empty, single-line email sender name.',
      );
    }
    return _saveEmailSenderDisplayName(normalized);
  }

  Future<bool> resetEmailSenderDisplayName() =>
      _saveEmailSenderDisplayName(null);

  Future<bool> _saveEmailSenderDisplayName(String? displayName) async {
    final service = _xmppService;
    if (service == null) return false;
    const setting = GlobalSettingId.emailSenderDisplayName;
    return _publishSettingsSnapshot(
      service: service,
      patch: {setting.jsonKey!: displayName},
      changedSettingIds: const {setting},
    );
  }

  Future<void> verifyEmailSenderDisplayNameApplication() async {
    await _applyEmailSenderDisplayName(
      state.emailSenderDisplayName,
      apply: false,
    );
  }

  Future<void> setChatSendOnEnter(bool enabled) async {
    await _emitLocalSettingsState(
      state.copyWith(chatSendOnEnter: enabled),
      changedSettingIds: const {GlobalSettingId.chatSendOnEnter},
    );
  }

  Future<void> setEmailSendOnEnter(bool enabled) async {
    await _emitLocalSettingsState(
      state.copyWith(emailSendOnEnter: enabled),
      changedSettingIds: const {GlobalSettingId.emailSendOnEnter},
    );
  }

  Future<void> setEmailSendConfirmation(bool enabled) async {
    await _emitLocalSettingsState(
      state.copyWith(emailSendConfirmationEnabled: enabled),
      changedSettingIds: const {GlobalSettingId.emailSendConfirmation},
    );
  }

  Future<void> snoozeFeedbackPrompt() async {
    if (_normalizedAccountJid(_xmppService?.myJid) == null) {
      return;
    }
    final nextState = state.copyWith(
      feedbackPromptNextDisplayAt: _now().toUtc().add(
        _feedbackPromptSnoozeDelay,
      ),
      feedbackPromptDismissed: false,
      feedbackPromptVisible: false,
    );
    await _emitLocalSettingsState(
      nextState,
      changedSettingIds: const {GlobalSettingId.feedbackPromptTracking},
    );
    _scheduleFeedbackPrompt(nextState);
  }

  void showFeedbackPrompt() {
    if (_normalizedAccountJid(_xmppService?.myJid) == null ||
        state.feedbackPromptVisible) {
      return;
    }
    _cancelFeedbackPromptTimer();
    emit(state.copyWith(feedbackPromptVisible: true));
  }

  Future<void> dismissFeedbackPrompt({required String accountJid}) async {
    final normalizedAccountJid = _normalizedAccountJid(accountJid);
    if (normalizedAccountJid == null) {
      return;
    }
    final principalJid = _normalizedAccountJid(_xmppService?.myJid);
    final accountKey = _accountKeyForJid(normalizedAccountJid)!;
    if (sameBareAddress(normalizedAccountJid, principalJid)) {
      _cancelFeedbackPromptTimer();
      await _emitLocalSettingsState(
        state.copyWith(
          feedbackPromptDismissed: true,
          feedbackPromptVisible: false,
        ),
        changedSettingIds: const {GlobalSettingId.feedbackPromptTracking},
      );
      return;
    }
    final accountJson = _accountSettingsJsonByKey[accountKey];
    if (accountJson == null) {
      return;
    }
    _accountSettingsJsonByKey[accountKey] = _accountJsonFromState(
      _accountStateFromJson(
        accountJson,
      ).copyWith(feedbackPromptDismissed: true, feedbackPromptVisible: false),
    );
    await _persistHydratedEnvelope();
  }

  SettingsState _feedbackPromptStateForNow(SettingsState currentState) {
    if (currentState.feedbackPromptDismissed) {
      return currentState.copyWith(feedbackPromptVisible: false);
    }
    final now = _now().toUtc();
    final nextDisplayAt =
        currentState.feedbackPromptNextDisplayAt?.toUtc() ??
        now.add(_feedbackPromptInitialDelay);
    return currentState.copyWith(
      feedbackPromptNextDisplayAt: nextDisplayAt,
      feedbackPromptVisible: !now.isBefore(nextDisplayAt),
    );
  }

  void _refreshFeedbackPromptSchedule() {
    if (_normalizedAccountJid(_xmppService?.myJid) == null) {
      _cancelFeedbackPromptTimer();
      return;
    }
    final nextState = _feedbackPromptStateForNow(state);
    if (nextState != state) {
      emit(nextState);
      _persistVisibleState(nextState);
    }
    _scheduleFeedbackPrompt(nextState);
  }

  void _scheduleFeedbackPrompt(SettingsState currentState) {
    _cancelFeedbackPromptTimer();
    final nextDisplayAt = currentState.feedbackPromptNextDisplayAt;
    if (_normalizedAccountJid(_xmppService?.myJid) == null ||
        currentState.feedbackPromptDismissed ||
        currentState.feedbackPromptVisible ||
        nextDisplayAt == null) {
      return;
    }
    final delay = nextDisplayAt.toUtc().difference(_now().toUtc());
    if (delay <= Duration.zero) {
      _refreshFeedbackPromptSchedule();
      return;
    }
    _feedbackPromptTimer = Timer(delay, _refreshFeedbackPromptSchedule);
  }

  void _cancelFeedbackPromptTimer() {
    _feedbackPromptTimer?.cancel();
    _feedbackPromptTimer = null;
  }

  Future<void> setColorfulAvatars(bool colorfulAvatars) async {
    await _emitLocalSettingsState(
      state.copyWith(colorfulAvatars: colorfulAvatars),
      changedSettingIds: const {GlobalSettingId.colorfulAvatars},
    );
  }

  Future<void> setConfirmationEnabled(
    ConfirmationPrompt prompt,
    bool enabled,
  ) async {
    final skipped = state.skippedConfirmations.toSet();
    if (enabled) {
      skipped.remove(prompt);
    } else {
      skipped.add(prompt);
    }
    await _emitLocalSettingsState(
      state.copyWith(skippedConfirmations: skipped),
      changedSettingIds: const {GlobalSettingId.confirmationPrompts},
    );
  }

  Future<void> markEmailForwardingGuideSeen() async {
    if (state.emailForwardingGuideSeen) {
      return;
    }
    await _emitLocalSettingsState(
      state.copyWith(emailForwardingGuideSeen: true),
      changedSettingIds: const {GlobalSettingId.emailForwardingGuideSeen},
    );
  }

  SavedLoginStore? get _savedLoginStore {
    final credentials = _credentialStore;
    return credentials == null ? null : SavedLoginStore(credentials);
  }

  Future<void> refreshOfflineAccess() => _updateOfflineAccess(null);

  Future<void> setAllowOfflineAccess(bool enabled) =>
      _updateOfflineAccess(enabled);

  Future<void> _updateOfflineAccess(bool? enabled) async {
    final activation = _accountActivation;
    final principal = _normalizedAccountJid(_xmppService?.myJid);
    final store = _savedLoginStore;
    if (principal == null || store == null) return;
    final previous = _pendingSettingsWrites[GlobalSettingId.allowOfflineAccess];
    final completion = Completer<void>();
    final operation = completion.future;
    _pendingSettingsWrites[GlobalSettingId.allowOfflineAccess] = operation;
    emit(state.markGlobalSettingsLoading({GlobalSettingId.allowOfflineAccess}));
    var saved = false;
    try {
      await previous;
      if (activation != _accountActivation ||
          _normalizedAccountJid(_xmppService?.myJid) != principal) {
        return;
      }
      if (enabled == null) {
        final access = await store.readAccess(principal);
        saved = access != SavedLoginAccess.unavailable;
        enabled = access == SavedLoginAccess.offline;
      } else {
        saved = await store.writeAccess(principal, enabled);
      }
      if (saved &&
          activation == _accountActivation &&
          _normalizedAccountJid(_xmppService?.myJid) == principal) {
        emit(state.copyWith(allowOfflineAccess: enabled));
      }
    } finally {
      completion.complete();
      if (identical(
        _pendingSettingsWrites[GlobalSettingId.allowOfflineAccess],
        operation,
      )) {
        _pendingSettingsWrites.remove(GlobalSettingId.allowOfflineAccess);
        if (activation == _accountActivation &&
            _normalizedAccountJid(_xmppService?.myJid) == principal) {
          var next = state.clearGlobalSettingsLoading({
            GlobalSettingId.allowOfflineAccess,
          });
          if (!saved) {
            next = next.markGlobalSettingsFailed({
              GlobalSettingId.allowOfflineAccess,
            });
          }
          emit(next);
        }
      }
    }
  }

  Future<bool?> accountWelcomeShownFor(String? accountJid) async {
    final principal = _normalizedAccountJid(accountJid);
    if (principal == null) return true;
    return _savedLoginStore?.welcomeShown(principal);
  }

  Future<bool> markAccountWelcomeShownFor(String? accountJid) async {
    final activation = _accountActivation;
    final principal = _normalizedAccountJid(accountJid);
    if (principal == null ||
        _normalizedAccountJid(_xmppService?.myJid) != principal) {
      return false;
    }
    await _pendingSettingsWrites[GlobalSettingId.allowOfflineAccess];
    if (_normalizedAccountJid(_xmppService?.myJid) != principal ||
        state.globalSettingStatuses[GlobalSettingId.allowOfflineAccess] ==
            RequestStatus.failure) {
      return false;
    }
    final credentials = _credentialStore;
    if (credentials == null) return false;
    final remembered = await credentials.readResult(
      key: rememberMeChoiceCredentialKey(),
    );
    if (remembered is CredentialReadFailure) return false;
    final rememberMe =
        remembered is CredentialReadAbsent ||
        remembered is CredentialReadValue && remembered.value == 'true';
    final choice = state.allowOfflineAccess;
    if (choice == null) return false;
    final store = _savedLoginStore;
    if (store == null ||
        await store.readAccess(principal) == SavedLoginAccess.unavailable) {
      return false;
    }
    if (activation != _accountActivation ||
        _normalizedAccountJid(_xmppService?.myJid) != principal) {
      return false;
    }
    if (rememberMe && !await store.writeAccess(principal, choice)) {
      return false;
    }
    if (_normalizedAccountJid(_xmppService?.myJid) != principal) return false;
    if (activation != _accountActivation) return false;
    final saved = await store.completeWelcome(principal);
    return saved &&
        activation == _accountActivation &&
        _normalizedAccountJid(_xmppService?.myJid) == principal;
  }

  Future<bool> emailWebViewTipShownFor(String? accountJid) async {
    final normalized = _normalizedAccountJid(accountJid);
    if (normalized == null) {
      return true;
    }
    final shown = await _readEmailWebViewTipShown();
    return shown.contains(normalized);
  }

  Future<void> markEmailWebViewTipShownFor(String? accountJid) async {
    final normalized = _normalizedAccountJid(accountJid);
    if (normalized == null) {
      return;
    }
    final shown = await _readEmailWebViewTipShown();
    if (shown.contains(normalized)) {
      return;
    }
    await _writeEmailWebViewTipShown({...shown, normalized});
  }

  Future<bool> calendarTaskDragTipShownFor(String? accountJid) async {
    final normalized = _normalizedAccountJid(accountJid);
    if (normalized == null) {
      return true;
    }
    final shown = await _readCalendarTaskDragTipShown();
    return shown.contains(normalized);
  }

  Future<void> markCalendarTaskDragTipShownFor(String? accountJid) async {
    final normalized = _normalizedAccountJid(accountJid);
    if (normalized == null) {
      return;
    }
    final shown = await _readCalendarTaskDragTipShown();
    if (shown.contains(normalized)) {
      return;
    }
    await _writeCalendarTaskDragTipShown({...shown, normalized});
  }

  bool recoveryAvailableForAccount(String? accountJid) =>
      _normalizedAxiRecoveryAccountJid(accountJid) != null;

  Future<bool> recoveryWelcomeDismissedFor(String? accountJid) async {
    final normalized = _normalizedAxiRecoveryAccountJid(accountJid);
    if (normalized == null) {
      return true;
    }
    final dismissed = await _readRecoveryWelcomeDismissals();
    return dismissed.contains(normalized);
  }

  Future<void> dismissRecoveryWelcomeFor(String? accountJid) async {
    final normalized = _normalizedAxiRecoveryAccountJid(accountJid);
    if (normalized == null) {
      return;
    }
    final dismissed = await _readRecoveryWelcomeDismissals();
    if (dismissed.contains(normalized)) {
      return;
    }
    await _writeRecoveryWelcomeDismissals({...dismissed, normalized});
  }

  Future<provisioning.RecoveryStatus?> recoveryStatus({
    required String? accountJid,
    required String password,
  }) async {
    final normalized = _normalizedAxiRecoveryAccountJid(accountJid);
    if (normalized == null) {
      return null;
    }
    if (password.trim().isEmpty) {
      return null;
    }
    _log.info(
      'Loading recovery status: '
      'accountDomain=${addressDomainPart(normalized) ?? ''}',
    );
    try {
      final status = await _recoveryClient.recoveryStatus(
        email: normalized,
        password: password,
      );
      _log.info(
        'Loaded recovery status: '
        'emailConfigured=${status.recoveryEmailConfigured} '
        'totpConfigured=${status.totpConfigured}',
      );
      return status;
    } on provisioning.EmailProvisioningApiException catch (error, stackTrace) {
      _log.warning(
        'Recovery status failed: '
        'type=${error.runtimeType} '
        'status=${error.statusCode ?? ''} '
        'recoverable=${error.isRecoverable} '
        'debug=${error.debugMessage ?? ''}',
        error,
        stackTrace,
      );
      rethrow;
    }
  }

  Future<provisioning.RecoveryEmailChallenge?> startRecoveryEmailSetup({
    required String? accountJid,
    required String password,
    required String recoveryEmail,
  }) async {
    final normalized = _normalizedAxiRecoveryAccountJid(accountJid);
    if (normalized == null) {
      return null;
    }
    _log.info(
      'Starting recovery email setup: '
      'accountDomain=${addressDomainPart(normalized) ?? ''} '
      'recoveryEmailProvided=${recoveryEmail.trim().isNotEmpty}',
    );
    try {
      final challenge = await _recoveryClient.startRecoveryEmailSetup(
        email: normalized,
        password: password,
        recoveryEmail: recoveryEmail,
      );
      _log.info('Started recovery email setup.');
      return challenge;
    } on provisioning.EmailProvisioningApiException catch (error, stackTrace) {
      _log.warning(
        'Recovery email setup failed: '
        'type=${error.runtimeType} '
        'status=${error.statusCode ?? ''} '
        'recoverable=${error.isRecoverable} '
        'debug=${error.debugMessage ?? ''}',
        error,
        stackTrace,
      );
      rethrow;
    }
  }

  Future<void> confirmRecoveryEmailSetup({
    required String? accountJid,
    required String password,
    required String challenge,
    required String code,
  }) async {
    final normalized = _normalizedAxiRecoveryAccountJid(accountJid);
    if (normalized == null) {
      return;
    }
    await _recoveryClient.confirmRecoveryEmailSetup(
      email: normalized,
      password: password,
      challenge: challenge,
      code: code,
    );
  }

  Future<void> removeRecoveryEmail({
    required String? accountJid,
    required String password,
  }) async {
    final normalized = _normalizedAxiRecoveryAccountJid(accountJid);
    if (normalized == null) {
      return;
    }
    await _recoveryClient.removeRecoveryEmail(
      email: normalized,
      password: password,
    );
  }

  Future<provisioning.RecoveryTotpSetup?> startRecoveryTotpSetup({
    required String? accountJid,
    required String password,
  }) async {
    final normalized = _normalizedAxiRecoveryAccountJid(accountJid);
    if (normalized == null) {
      return null;
    }
    return _recoveryClient.startRecoveryTotpSetup(
      email: normalized,
      password: password,
    );
  }

  Future<void> confirmRecoveryTotpSetup({
    required String? accountJid,
    required String password,
    required String code,
    String? challenge,
  }) async {
    final normalized = _normalizedAxiRecoveryAccountJid(accountJid);
    if (normalized == null) {
      return;
    }
    await _recoveryClient.confirmRecoveryTotpSetup(
      email: normalized,
      password: password,
      code: code,
      challenge: challenge,
    );
  }

  Future<void> removeRecoveryTotp({
    required String? accountJid,
    required String password,
  }) async {
    final normalized = _normalizedAxiRecoveryAccountJid(accountJid);
    if (normalized == null) {
      return;
    }
    await _recoveryClient.removeRecoveryTotp(
      email: normalized,
      password: password,
    );
  }

  Future<provisioning.RecoveryEmailChallenge?> startRecoveryEmailReset({
    required String? accountJid,
    required String recoveryEmail,
  }) async {
    final normalized = _normalizedAxiRecoveryAccountJid(accountJid);
    if (normalized == null) {
      return null;
    }
    return _recoveryClient.startRecoveryEmailReset(
      email: normalized,
      recoveryEmail: recoveryEmail,
    );
  }

  Future<provisioning.RecoveryResetToken?> verifyRecoveryEmailReset({
    required String? accountJid,
    required String challenge,
    required String code,
  }) async {
    final normalized = _normalizedAxiRecoveryAccountJid(accountJid);
    if (normalized == null) {
      return null;
    }
    return _recoveryClient.verifyRecoveryEmailReset(
      email: normalized,
      challenge: challenge,
      code: code,
    );
  }

  Future<provisioning.RecoveryResetToken?> verifyRecoveryTotpReset({
    required String? accountJid,
    required String code,
  }) async {
    final normalized = _normalizedAxiRecoveryAccountJid(accountJid);
    if (normalized == null) {
      return null;
    }
    return _recoveryClient.verifyRecoveryTotpReset(
      email: normalized,
      code: code,
    );
  }

  Future<void> resetPasswordWithRecovery({
    required String? accountJid,
    required String resetToken,
    required String newPassword,
  }) async {
    final normalized = _normalizedAxiRecoveryAccountJid(accountJid);
    if (normalized == null) {
      return;
    }
    await _recoveryClient.resetPasswordWithRecovery(
      email: normalized,
      resetToken: resetToken,
      newPassword: newPassword,
    );
  }

  Future<void> setLowMotion(bool lowMotion) async {
    await _emitLocalSettingsState(
      state.copyWith(lowMotion: lowMotion),
      changedSettingIds: const {GlobalSettingId.lowMotion},
    );
  }

  Future<void> setReconnectOverlayVisibility(
    ReconnectOverlayVisibility visibility,
  ) async {
    await _emitLocalSettingsState(
      state.copyWith(reconnectOverlayVisibility: visibility),
      changedSettingIds: const {GlobalSettingId.reconnectOverlayVisibility},
    );
  }

  Future<void> setIndicateTyping(bool indicateTyping) async {
    await _emitLocalSettingsState(
      state.copyWith(indicateTyping: indicateTyping),
      changedSettingIds: const {GlobalSettingId.typingIndicators},
    );
  }

  Future<void> setEmailComposerWatermark(bool enabled) async {
    await _emitLocalSettingsState(
      state.copyWith(emailComposerWatermarkEnabled: enabled),
      changedSettingIds: const {GlobalSettingId.emailComposerWatermark},
    );
  }

  Future<void> setEmailEncryptionBetaEnabled(
    String address,
    bool enabled,
  ) async {
    final normalized = normalizedAddressValue(address);
    if (normalized == null ||
        normalized.isEmpty ||
        !normalized.isValidEmailAddress) {
      throw ArgumentError.value(
        address,
        'address',
        'Expected a valid email address.',
      );
    }
    final nextMap = Map<String, bool>.from(
      state.emailEncryptionBetaEnabledByAddress,
    );
    if (enabled) {
      nextMap[normalized] = true;
    } else {
      nextMap.remove(normalized);
    }
    await _emitLocalSettingsState(
      state.copyWith(emailEncryptionBetaEnabledByAddress: nextMap),
      changedSettingIds: const {GlobalSettingId.emailEncryptionBeta},
    );
  }

  bool showsDonationPromptFor(String accountJid) {
    final key = _accountKeyForJid(accountJid);
    return key != null &&
        key == _donationAccountKey &&
        key == _accountKeyForJid(_xmppService?.myJid) &&
        state.donationPromptEligible &&
        (_capability ?? const Capability()).canShowDonationRequest;
  }

  void setDonationForeground(bool foreground) {
    if (_donationForeground == foreground) return;
    _donationForeground = foreground;
    if (foreground) {
      _scheduleDonationCheckpoint();
    } else {
      _pauseDonationClock();
    }
  }

  void _scheduleDonationCheckpoint() {
    _donationCheckpoint?.cancel();
    final key = _donationAccountKey;
    if (!_donationForeground ||
        key == null ||
        key != _accountKeyForJid(_xmppService?.myJid) ||
        !(_capability ?? const Capability()).canShowDonationRequest ||
        state.donationPromptHidden ||
        state.donationPromptEligible) {
      _donationStartedAt = null;
      return;
    }
    final remaining =
        _donationDelay -
        Duration(milliseconds: state.donationForegroundMilliseconds);
    _donationStartedAt = _donationClock();
    _donationCheckpoint = Timer(
      remaining < _donationCheckpointInterval
          ? remaining
          : _donationCheckpointInterval,
      () {
        _saveDonationElapsed(key);
        _scheduleDonationCheckpoint();
      },
    );
  }

  void _pauseDonationClock({bool clearAccount = false}) {
    final key = _donationAccountKey;
    if (clearAccount) _donationAccountKey = null;
    _donationCheckpoint?.cancel();
    if (key != null) _saveDonationElapsed(key);
  }

  void _saveDonationElapsed(String accountKey) {
    final start = _donationStartedAt;
    _donationStartedAt = null;
    if (start == null) return;
    final now = _donationClock();
    if (now == null || now <= start) return;
    final elapsed = now - start;
    final account = _accountSettingsJsonByKey[accountKey];
    if (account == null) return;
    final stored = account[_donationTimeKey];
    final previous = stored is int && stored >= 0 ? stored : 0;
    final total = (previous + elapsed).clamp(0, _donationDelay.inMilliseconds);
    if (total == previous) return;
    if (accountKey == _visibleAccountKey &&
        accountKey == _accountKeyForJid(_xmppService?.myJid)) {
      emit(state.copyWith(donationForegroundMilliseconds: total));
      return;
    }
    _accountSettingsJsonByKey[accountKey] = {
      ...account,
      _donationTimeKey: total,
    };
    unawaited(_writeDonationSettings());
  }

  Future<bool> _writeDonationSettings({String? hideFor}) async {
    final envelope = _settingsEnvelope(hideDonationFor: hideFor);
    try {
      final write = HydratedBloc.storage.write(storageToken, envelope);
      if (hideFor == null) {
        await write.timeout(const Duration(seconds: 5));
      } else {
        await write;
      }
      return true;
    } on FileSystemException catch (error, stack) {
      _log.warning('Could not save donation settings.', error, stack);
    } on TimeoutException catch (error, stack) {
      _log.warning('Timed out saving donation settings.', error, stack);
    }
    return false;
  }

  Future<bool> hideDonationPrompt({required String accountJid}) {
    final key = _donationAccountKey;
    if (key == null || !showsDonationPromptFor(accountJid)) {
      return Future.value(false);
    }
    return _pendingDonationHides.putIfAbsent(key, () async {
      try {
        if (!await _writeDonationSettings(hideFor: key) ||
            !showsDonationPromptFor(accountJid)) {
          return false;
        }
        emit(state.copyWith(donationPromptHidden: true));
        return true;
      } finally {
        _pendingDonationHides.remove(key);
      }
    });
  }

  Future<void> setHideCompletedScheduled(bool hide) async {
    await _emitLocalSettingsState(
      state.copyWith(hideCompletedScheduled: hide),
      changedSettingIds: const {GlobalSettingId.hideCompletedScheduled},
    );
  }

  Future<void> setCalendarTimeZone(String? id) async {
    if (id != null && DisplayTimeZone.named(id) == null) {
      throw ArgumentError.value(id, 'id');
    }
    await _emitLocalSettingsState(
      state.copyWith(calendarTimeZoneId: id),
      changedSettingIds: const {GlobalSettingId.calendarTimeZone},
    );
  }

  Future<void> setHideCompletedUnscheduled(bool hide) async {
    await _emitLocalSettingsState(
      state.copyWith(hideCompletedUnscheduled: hide),
      changedSettingIds: const {GlobalSettingId.hideCompletedUnscheduled},
    );
  }

  Future<void> setHideCompletedReminders(bool hide) async {
    await _emitLocalSettingsState(
      state.copyWith(hideCompletedReminders: hide),
      changedSettingIds: const {GlobalSettingId.hideCompletedReminders},
    );
  }

  Future<void> setHideCompletedCriticalPaths(bool hide) async {
    await _emitLocalSettingsState(
      state.copyWith(hideCompletedCriticalPaths: hide),
      changedSettingIds: const {GlobalSettingId.hideCompletedCriticalPaths},
    );
  }

  Future<void> setHideCompletedTaskPage(bool hide) async {
    await _emitLocalSettingsState(
      state.copyWith(
        hideCompletedUnscheduled: hide,
        hideCompletedReminders: hide,
        hideCompletedCriticalPaths: hide,
      ),
      changedSettingIds: const {
        GlobalSettingId.hideCompletedUnscheduled,
        GlobalSettingId.hideCompletedReminders,
        GlobalSettingId.hideCompletedCriticalPaths,
      },
    );
  }

  Future<void> saveUnscheduledSidebarOrder(List<String> order) async {
    await _emitLocalSettingsState(
      state.copyWith(unscheduledSidebarOrder: List<String>.from(order)),
      changedSettingIds: const {GlobalSettingId.unscheduledSidebarOrder},
    );
  }

  Future<void> saveReminderSidebarOrder(List<String> order) async {
    await _emitLocalSettingsState(
      state.copyWith(reminderSidebarOrder: List<String>.from(order)),
      changedSettingIds: const {GlobalSettingId.reminderSidebarOrder},
    );
  }

  Future<void> updateCalendarTaskListSortMode(
    CalendarTaskListSortMode mode,
  ) async {
    await _emitLocalSettingsState(
      state.copyWith(calendarTaskListSortMode: mode),
      changedSettingIds: const {GlobalSettingId.calendarTaskListSortMode},
    );
  }

  Future<void> updateMessageTextSize(MessageTextSize messageTextSize) async {
    await _emitLocalSettingsState(
      state.copyWith(messageTextSize: messageTextSize),
      changedSettingIds: const {GlobalSettingId.messageTextSize},
    );
  }

  Future<void> updateMessageAlignment(MessageAlignment alignment) async {
    await _emitLocalSettingsState(
      state.copyWith(messageAlignment: alignment),
      changedSettingIds: const {GlobalSettingId.messageAlignment},
    );
  }

  Future<void> setAutoLoadEmailImages(bool enabled) async {
    await _emitLocalSettingsState(
      state.copyWith(autoLoadEmailImages: enabled),
      changedSettingIds: const {GlobalSettingId.emailImageAutoload},
    );
  }

  void primeAttachmentAutoDownloadSettings() {
    unawaited(
      setAttachmentAutoDownloadSettings(
        imagesEnabled: state.autoDownloadImages,
        videosEnabled: state.autoDownloadVideos,
        documentsEnabled: state.autoDownloadDocuments,
        archivesEnabled: state.autoDownloadArchives,
        force: true,
      ),
    );
  }

  Future<void> setAttachmentAutoDownloadSettings({
    required bool imagesEnabled,
    required bool videosEnabled,
    required bool documentsEnabled,
    required bool archivesEnabled,
    bool force = false,
  }) async {
    if (!force &&
        state.autoDownloadImages == imagesEnabled &&
        state.autoDownloadVideos == videosEnabled &&
        state.autoDownloadDocuments == documentsEnabled &&
        state.autoDownloadArchives == archivesEnabled) {
      return;
    }
    final nextState = state.copyWith(
      autoDownloadImages: imagesEnabled,
      autoDownloadVideos: videosEnabled,
      autoDownloadDocuments: documentsEnabled,
      autoDownloadArchives: archivesEnabled,
    );
    await _emitLocalSettingsState(
      nextState,
      changedSettingIds: const {
        GlobalSettingId.attachmentAutoDownloadImages,
        GlobalSettingId.attachmentAutoDownloadVideos,
        GlobalSettingId.attachmentAutoDownloadDocuments,
        GlobalSettingId.attachmentAutoDownloadArchives,
      },
    );
  }

  Future<void> saveDisplayedSetting(GlobalSettingId settingId) async {
    if (!state.hasPendingDisplayedValue(settingId)) return;
    await _emitLocalSettingsState(state, changedSettingIds: {settingId});
  }

  Future<void> _emitLocalSettingsState(
    SettingsState nextState, {
    Iterable<GlobalSettingId> changedSettingIds = const {},
  }) async {
    final changedSettingIdsSet = changedSettingIds.toSet();
    final hadPendingDeviceAppearanceMigration =
        _deviceAppearanceMigrationPending;
    final hadPendingDeviceCalendarViewMigration =
        _deviceCalendarViewMigrationPending;
    nextState = _scopeNextState(nextState, changedSettingIdsSet);
    final deviceSettingsMigrationCompleted =
        (hadPendingDeviceAppearanceMigration &&
            !_deviceAppearanceMigrationPending) ||
        (hadPendingDeviceCalendarViewMigration &&
            !_deviceCalendarViewMigrationPending);
    final changedSyncedSettingIds = state
        .changedGlobalSettingIds(nextState, hints: changedSettingIdsSet)
        .where((settingId) => settingId.isSynced)
        .toSet();
    if (nextState == state) {
      if (deviceSettingsMigrationCompleted) {
        await _persistHydratedEnvelope();
      }
      final selected = changedSettingIdsSet.singleOrNull;
      if (selected == null || !selected.isSynced) return;
      changedSyncedSettingIds.add(selected);
    }
    final service = _xmppService;
    final patch = <String, dynamic>{};
    late final syncedSettings = nextState.syncedSettingsJson;
    for (final settingId in changedSyncedSettingIds) {
      final key = settingId.jsonKey;
      if (key != null) {
        patch[key] = syncedSettings[key];
      }
    }
    if (changedSyncedSettingIds.isNotEmpty && service?.myJid != null) {
      if (!service!.protocolActionsReady) {
        return;
      }
      await _publishSettingsSnapshot(
        service: service,
        patch: patch,
        changedSettingIds: changedSyncedSettingIds,
      );
      return;
    }
    emit(nextState);
    _persistVisibleState(nextState);
    _applySettingsSideEffects(nextState);
    if (deviceSettingsMigrationCompleted) await _persistHydratedEnvelope();
  }

  Future<bool> _publishSettingsSnapshot({
    required XmppService service,
    required Map<String, dynamic> patch,
    required Set<GlobalSettingId> changedSettingIds,
  }) async {
    if (changedSettingIds.any(state.isGlobalSettingLoading)) return false;
    final activation = _accountActivation;
    final jid = service.myJid;
    if (jid == null || !service.protocolActionsReady) return false;
    bool isCurrent() =>
        activation == _accountActivation &&
        !_settingsWritesDetached.isCompleted &&
        sameBareAddress(service.myJid, jid);
    final senderSave =
        changedSettingIds.contains(GlobalSettingId.emailSenderDisplayName)
        ? _SenderNameSave()
        : null;
    if (senderSave != null) _senderNameSave = senderSave;
    emit(state.markGlobalSettingsLoading(changedSettingIds));
    var saved = false;
    try {
      saved = await Future.any([
        service.applySettingsSyncPatchAndWait(patch),
        _settingsWritesDetached.future.then((_) => false),
      ]);
      if (!isCurrent()) return false;
      if (saved) {
        for (final key in patch.keys) {
          _failedSettingValues.remove(key);
        }
        final legacy = Map<String, dynamic>.of(state.settingsSyncPendingPatch)
          ..removeWhere((key, _) => patch.containsKey(key));
        final next = state
            .replaceSyncedSettingsJson({...state.syncedSettingsJson, ...patch})
            .copyWith(settingsSyncPendingPatch: legacy);
        emit(next);
        _persistVisibleState(next);
        _applySettingsSideEffects(next);
      }
      if (senderSave == null) return saved;

      final name = state.emailSenderDisplayName;
      if (!saved && senderSave.pending != (name: name)) return false;
      final applied = await _applyEmailSenderDisplayName(
        name,
        save: senderSave,
      );
      if (!isCurrent()) return false;
      if (state.emailSenderDisplayName != name) {
        _senderNameSave = null;
        await _applyEmailSenderDisplayName(state.emailSenderDisplayName);
        return false;
      }
      return saved && applied;
    } finally {
      if (identical(_senderNameSave, senderSave)) _senderNameSave = null;
      if (isCurrent()) {
        var next = state.clearGlobalSettingsLoading(changedSettingIds);
        if (!saved) {
          _failedSettingValues.addAll(patch);
          next = next.markGlobalSettingsFailed(changedSettingIds);
        }
        emit(next);
      }
    }
  }

  Future<void> _handleRemoteSettingsSync(
    ({
      String accountJid,
      Map<String, dynamic> current,
      Map<String, dynamic> pendingPatch,
    })
    syncedSettings,
  ) async {
    final principalJid = _normalizedAccountJid(_xmppService?.myJid);
    if (principalJid == null ||
        !sameBareAddress(syncedSettings.accountJid, principalJid)) {
      return;
    }
    final previousDisplayName = state.emailSenderDisplayName;
    final pending = state.settingsSyncPendingPatch;
    for (final entry in pending.entries) {
      _failedSettingValues.putIfAbsent(entry.key, () => entry.value);
    }
    final confirmed = GlobalSettingId.syncedSettings.where((setting) {
      final key = setting.jsonKey;
      return _failedSettingValues.containsKey(key) &&
          syncedSettings.current.containsKey(key) &&
          const DeepCollectionEquality().equals(
            _failedSettingValues[key],
            syncedSettings.current[key],
          );
    }).toSet();
    for (final setting in confirmed) {
      _failedSettingValues.remove(setting.jsonKey);
    }
    final legacy = Map<String, dynamic>.of(pending)
      ..removeWhere((key, _) => syncedSettings.current.containsKey(key));
    final nextState = state
        .replaceSyncedSettingsJson(syncedSettings.current)
        .clearGlobalSettingsLoading(
          confirmed.where((setting) => !state.isGlobalSettingLoading(setting)),
        )
        .copyWith(settingsSyncPendingPatch: legacy)
        .markGlobalSettingsFailed(
          GlobalSettingId.syncedSettings
              .where(
                (id) =>
                    _failedSettingValues.containsKey(id.jsonKey) &&
                    !state.isGlobalSettingLoading(id),
              )
              .toSet(),
        );
    if (nextState == state) {
      return;
    }
    emit(nextState);
    _persistVisibleState(nextState);
    _applySettingsSideEffects(nextState);
    final senderKey = GlobalSettingId.emailSenderDisplayName.jsonKey!;
    if (previousDisplayName != nextState.emailSenderDisplayName ||
        confirmed.contains(GlobalSettingId.emailSenderDisplayName) ||
        (pending.containsKey(senderKey) && !legacy.containsKey(senderKey))) {
      await _applyEmailSenderDisplayName(nextState.emailSenderDisplayName);
    }
  }

  Future<bool> _applyEmailSenderDisplayName(
    String? displayName, {
    bool apply = true,
    _SenderNameSave? save,
  }) async {
    final activeSave = _senderNameSave;
    if (save == null && activeSave != null) {
      if (apply) activeSave.pending = (name: displayName);
      return false;
    }
    final emailService = _emailService;
    final principalJid = _normalizedAccountJid(_xmppService?.myJid);
    if (emailService == null || principalJid == null) return false;
    final activation = _accountActivation;
    bool isCurrent() =>
        identical(_senderNameSave, save) &&
        !_settingsWritesDetached.isCompleted &&
        activation == _accountActivation &&
        _visibleAccountKey == _accountKeyForJid(principalJid) &&
        identical(_emailService, emailService) &&
        sameBareAddress(_xmppService?.myJid, principalJid) &&
        sameBareAddress(emailService.activeAccount?.address, principalJid) &&
        !state.settingsSyncPendingPatch.containsKey(
          GlobalSettingId.emailSenderDisplayName.jsonKey,
        ) &&
        state.emailSenderDisplayName == displayName;

    return _emailSenderNameApplications.run(() async {
      if (!isCurrent()) return false;
      var verified = await emailService.isSenderDisplayNameApplied(displayName);
      if (!isCurrent()) return false;
      if (apply && verified != true) {
        final applied = await emailService.setSenderDisplayName(displayName);
        if (!isCurrent()) return false;
        verified =
            applied &&
            await emailService.isSenderDisplayNameApplied(displayName) == true;
      }
      if (!isCurrent()) return false;
      _setEmailSenderDisplayNameApplicationStatus(switch (verified) {
        true => RequestStatus.success,
        false => RequestStatus.failure,
        null => RequestStatus.none,
      });
      return verified == true;
    });
  }

  void _setEmailSenderDisplayNameApplicationStatus(RequestStatus status) {
    if (state.emailSenderDisplayNameApplicationStatus == status) {
      return;
    }
    emit(state.copyWith(emailSenderDisplayNameApplicationStatus: status));
  }

  void _applySettingsSideEffects(SettingsState nextState) {
    _applyAttachmentAutoDownloadSettings(nextState);
    _applyForegroundNotificationSettings(nextState);
    _xmppService?.updateMessageRequestSettings(
      unknownSenderPolicy: nextState.unknownSenderPolicy,
    );
  }

  void _applyAttachmentAutoDownloadSettings(SettingsState nextState) {
    _xmppService?.updateAttachmentAutoDownloadSettings(
      imagesEnabled: nextState.autoDownloadImages,
      videosEnabled: nextState.autoDownloadVideos,
      documentsEnabled: nextState.autoDownloadDocuments,
      archivesEnabled: nextState.autoDownloadArchives,
    );
  }

  void _applyForegroundNotificationSettings(SettingsState nextState) {
    _xmppService?.updateForegroundNotificationSettings(
      backgroundMessageNotificationsEnabled: _messageNotificationsEnabledFor(
        nextState,
      ),
      chatNotificationsMuted: nextState.chatNotificationsMuted,
      emailNotificationsMuted: nextState.emailNotificationsMuted,
      notificationPreviewsEnabled: nextState.notificationPreviewsEnabled,
    );
  }

  bool _messageNotificationsEnabledFor(SettingsState state) {
    return _capability?.canBackgroundMessaging != true ||
        state.backgroundMessagingEnabled;
  }

  SettingsState _scopeNextState(
    SettingsState nextState,
    Set<GlobalSettingId> changedSettingIds,
  ) {
    if (changedSettingIds.contains(
      GlobalSettingId.reconnectOverlayVisibility,
    )) {
      _bootstrapState = _bootstrapState.copyWith(
        reconnectOverlayVisibility: nextState.reconnectOverlayVisibility,
      );
    }
    if (changedSettingIds.contains(GlobalSettingId.themeMode) ||
        changedSettingIds.contains(GlobalSettingId.colorScheme) ||
        changedSettingIds.contains(GlobalSettingId.desktopLayout)) {
      _bootstrapState = _bootstrapState.copyWith(
        themeMode: nextState.themeMode,
        shadColor: nextState.shadColor,
        desktopPrimaryPaneFraction: nextState.desktopPrimaryPaneFraction,
      );
      _completeDeviceAppearanceMigration();
    }
    if (changedSettingIds.contains(GlobalSettingId.hideCompletedScheduled) ||
        changedSettingIds.contains(GlobalSettingId.hideCompletedUnscheduled) ||
        changedSettingIds.contains(GlobalSettingId.hideCompletedReminders) ||
        changedSettingIds.contains(
          GlobalSettingId.hideCompletedCriticalPaths,
        ) ||
        changedSettingIds.contains(GlobalSettingId.calendarTaskListSortMode)) {
      _bootstrapState = _bootstrapState.copyWith(
        hideCompletedScheduled: nextState.hideCompletedScheduled,
        hideCompletedUnscheduled: nextState.hideCompletedUnscheduled,
        hideCompletedReminders: nextState.hideCompletedReminders,
        hideCompletedCriticalPaths: nextState.hideCompletedCriticalPaths,
        calendarTaskListSortMode: nextState.calendarTaskListSortMode,
      );
      _completeDeviceCalendarViewMigration();
    }
    if (changedSettingIds.contains(GlobalSettingId.endpointConfig)) {
      _bootstrapState = _bootstrapState.copyWith(
        endpointConfig: nextState.endpointConfig,
      );
    }
    if (changedSettingIds.contains(GlobalSettingId.calendarTimeZone)) {
      _bootstrapState = _bootstrapState.copyWith(
        calendarTimeZoneId: nextState.calendarTimeZoneId,
      );
    }
    if (changedSettingIds.contains(GlobalSettingId.appIcon)) {
      _bootstrapState = _bootstrapState.copyWith(
        appIconStyle: nextState.appIconStyle,
      );
    }
    if (_normalizedAccountJid(_xmppService?.myJid) != null) {
      return _withBootstrapDeviceSettings(nextState);
    }
    return _bootstrapStateFrom(nextState);
  }

  SettingsState _bootstrapStateFrom(SettingsState state) {
    return SettingsState(
      language: state.language,
      themeMode: state.themeMode,
      shadColor: state.shadColor,
      desktopPrimaryPaneFraction: state.desktopPrimaryPaneFraction,
      endpointConfig: state.endpointConfig,
      appIconStyle: state.appIconStyle,
      lowMotion: state.lowMotion,
      reconnectOverlayVisibility: state.reconnectOverlayVisibility,
      hideCompletedScheduled: state.hideCompletedScheduled,
      hideCompletedUnscheduled: state.hideCompletedUnscheduled,
      hideCompletedReminders: state.hideCompletedReminders,
      hideCompletedCriticalPaths: state.hideCompletedCriticalPaths,
      unscheduledSidebarOrder: state.unscheduledSidebarOrder,
      reminderSidebarOrder: state.reminderSidebarOrder,
      calendarTaskListSortMode: state.calendarTaskListSortMode,
      calendarTimeZoneId: state.calendarTimeZoneId,
    );
  }

  SettingsState _newAccountSettingsState() {
    final defaults = _initialStateFor(_capability);
    return _withBootstrapDeviceSettings(
      defaults.copyWith(
        language: _bootstrapState.language,
        lowMotion: _bootstrapState.lowMotion,
      ),
    );
  }

  SettingsState _withBootstrapDeviceSettings(SettingsState state) {
    if (state.themeMode == _bootstrapState.themeMode &&
        state.shadColor == _bootstrapState.shadColor &&
        state.desktopPrimaryPaneFraction ==
            _bootstrapState.desktopPrimaryPaneFraction &&
        state.endpointConfig == _bootstrapState.endpointConfig &&
        state.appIconStyle == _bootstrapState.appIconStyle &&
        state.reconnectOverlayVisibility ==
            _bootstrapState.reconnectOverlayVisibility &&
        state.hideCompletedScheduled ==
            _bootstrapState.hideCompletedScheduled &&
        state.hideCompletedUnscheduled ==
            _bootstrapState.hideCompletedUnscheduled &&
        state.hideCompletedReminders ==
            _bootstrapState.hideCompletedReminders &&
        state.hideCompletedCriticalPaths ==
            _bootstrapState.hideCompletedCriticalPaths &&
        state.calendarTaskListSortMode ==
            _bootstrapState.calendarTaskListSortMode &&
        state.calendarTimeZoneId == _bootstrapState.calendarTimeZoneId) {
      return state;
    }
    return state.copyWith(
      themeMode: _bootstrapState.themeMode,
      shadColor: _bootstrapState.shadColor,
      desktopPrimaryPaneFraction: _bootstrapState.desktopPrimaryPaneFraction,
      endpointConfig: _bootstrapState.endpointConfig,
      appIconStyle: _bootstrapState.appIconStyle,
      reconnectOverlayVisibility: _bootstrapState.reconnectOverlayVisibility,
      hideCompletedScheduled: _bootstrapState.hideCompletedScheduled,
      hideCompletedUnscheduled: _bootstrapState.hideCompletedUnscheduled,
      hideCompletedReminders: _bootstrapState.hideCompletedReminders,
      hideCompletedCriticalPaths: _bootstrapState.hideCompletedCriticalPaths,
      calendarTaskListSortMode: _bootstrapState.calendarTaskListSortMode,
      calendarTimeZoneId: _bootstrapState.calendarTimeZoneId,
    );
  }

  void _persistVisibleState(SettingsState visibleState) {
    final accountKey = _accountKeyForJid(_xmppService?.myJid);
    if (accountKey != _visibleAccountKey) return;
    if (accountKey == null) {
      _bootstrapState = _bootstrapStateFrom(visibleState);
      return;
    }
    _accountSettingsJsonByKey[accountKey] = _accountJsonFromState(
      _withBootstrapDeviceSettings(visibleState),
    );
  }

  Map<String, dynamic> _accountJsonFromState(SettingsState state) {
    return Map<String, dynamic>.from(state.toJson())
      ..remove(_themeModeJsonKey)
      ..remove(_shadColorJsonKey)
      ..remove(_desktopPrimaryPaneFractionJsonKey)
      ..remove(_endpointConfigJsonKey)
      ..remove(_appIconStyleJsonKey)
      ..remove('reconnect_overlay_visibility')
      ..remove(_hideCompletedScheduledJsonKey)
      ..remove(_hideCompletedUnscheduledJsonKey)
      ..remove(_hideCompletedRemindersJsonKey)
      ..remove(_hideCompletedCriticalPathsJsonKey)
      ..remove(_calendarTaskListSortModeJsonKey)
      ..remove(GlobalSettingId.calendarTimeZone.jsonKey)
      ..remove('settings_sync_has_confirmed_snapshot')
      ..remove('settings_sync_confirmed_json');
  }

  void _migrateDeviceAppearanceFrom(Map<String, dynamic>? accountJson) {
    if (accountJson != null &&
        (accountJson.containsKey(_themeModeJsonKey) ||
            accountJson.containsKey(_shadColorJsonKey))) {
      final legacyAccountState = _settingsStateFromStoredJson(accountJson);
      _bootstrapState = _bootstrapState.copyWith(
        themeMode: legacyAccountState.themeMode,
        shadColor: legacyAccountState.shadColor,
      );
    }
    _completeDeviceAppearanceMigration();
  }

  void _completeDeviceAppearanceMigration() {
    _deviceAppearanceMigrationPending = false;
    for (final accountJson in _accountSettingsJsonByKey.values) {
      accountJson
        ..remove(_themeModeJsonKey)
        ..remove(_shadColorJsonKey);
    }
  }

  void _migrateDeviceCalendarViewFrom(Map<String, dynamic>? accountJson) {
    if (accountJson != null &&
        (accountJson.containsKey(_hideCompletedScheduledJsonKey) ||
            accountJson.containsKey(_hideCompletedUnscheduledJsonKey) ||
            accountJson.containsKey(_hideCompletedRemindersJsonKey) ||
            accountJson.containsKey(_hideCompletedCriticalPathsJsonKey) ||
            accountJson.containsKey(_calendarTaskListSortModeJsonKey))) {
      final legacyAccountState = _settingsStateFromStoredJson(accountJson);
      _bootstrapState = _bootstrapState.copyWith(
        hideCompletedScheduled: legacyAccountState.hideCompletedScheduled,
        hideCompletedUnscheduled: legacyAccountState.hideCompletedUnscheduled,
        hideCompletedReminders: legacyAccountState.hideCompletedReminders,
        hideCompletedCriticalPaths:
            legacyAccountState.hideCompletedCriticalPaths,
        calendarTaskListSortMode: legacyAccountState.calendarTaskListSortMode,
      );
    }
    _completeDeviceCalendarViewMigration();
  }

  void _completeDeviceCalendarViewMigration() {
    _deviceCalendarViewMigrationPending = false;
    for (final accountJson in _accountSettingsJsonByKey.values) {
      accountJson
        ..remove(_hideCompletedScheduledJsonKey)
        ..remove(_hideCompletedUnscheduledJsonKey)
        ..remove(_hideCompletedRemindersJsonKey)
        ..remove(_hideCompletedCriticalPathsJsonKey)
        ..remove(_calendarTaskListSortModeJsonKey);
    }
  }

  Map<String, dynamic> _bootstrapJsonFromState(SettingsState state) {
    return Map<String, dynamic>.from(_bootstrapStateFrom(state).toJson())
      ..remove('settings_sync_has_confirmed_snapshot')
      ..remove('settings_sync_confirmed_json')
      ..remove('settings_sync_pending_patch')
      ..removeWhere(
        (key, _) =>
            GlobalSettingId.syncedJsonKeys.contains(key) &&
            key != GlobalSettingId.unscheduledSidebarOrder.jsonKey &&
            key != GlobalSettingId.reminderSidebarOrder.jsonKey,
      );
  }

  SettingsState _accountStateFromJson(Map<String, dynamic> json) {
    return _withBootstrapDeviceSettings(_settingsStateFromStoredJson(json));
  }

  String? _accountKeyForJid(String? accountJid) {
    final normalized = _normalizedAccountJid(accountJid);
    if (normalized == null) {
      return null;
    }
    return crypto.sha256.convert(utf8.encode(normalized)).toString();
  }

  Map<String, dynamic>? _legacyConfirmedSettingsFrom(
    Map<String, dynamic>? json,
  ) {
    if (json?['settings_sync_has_confirmed_snapshot'] != true) {
      return null;
    }
    final raw = json?['settings_sync_confirmed_json'];
    if (raw is! Map) {
      return null;
    }
    return Map<String, dynamic>.unmodifiable(
      raw.map((key, value) => MapEntry(key.toString(), value)),
    );
  }

  String? _normalizedAccountJid(String? accountJid) {
    final normalized = normalizedBareAddressValue(accountJid);
    if (normalized == null || normalized.isEmpty) {
      return null;
    }
    return normalized;
  }

  String? _normalizedAxiAccountJid(String? accountJid) {
    final normalized = _normalizedAccountJid(accountJid);
    if (normalized == null || !isAxiJid(normalized)) {
      return null;
    }
    return normalized;
  }

  String? _normalizedAxiRecoveryAccountJid(String? accountJid) {
    if (!state.endpointConfig.isAxiImDomain) {
      return null;
    }
    return _normalizedAxiAccountJid(accountJid);
  }

  Future<Set<String>> _readRecoveryWelcomeDismissals() async {
    return _readDismissedAccounts(_recoveryWelcomeDismissedKey);
  }

  Future<Set<String>> _readEmailWebViewTipShown() async {
    return _readDismissedAccounts(_emailWebViewTipShownKey);
  }

  Future<Set<String>> _readCalendarTaskDragTipShown() async {
    return _readDismissedAccounts(_calendarTaskDragTipShownKey);
  }

  Future<void> _writeEmailWebViewTipShown(Set<String> shownAccounts) async {
    await _writeDismissedAccounts(
      key: _emailWebViewTipShownKey,
      dismissedAccounts: shownAccounts,
    );
  }

  Future<void> _writeCalendarTaskDragTipShown(Set<String> shownAccounts) async {
    await _writeDismissedAccounts(
      key: _calendarTaskDragTipShownKey,
      dismissedAccounts: shownAccounts,
    );
  }

  Future<void> _writeRecoveryWelcomeDismissals(
    Set<String> dismissedAccounts,
  ) async {
    await _writeDismissedAccounts(
      key: _recoveryWelcomeDismissedKey,
      dismissedAccounts: dismissedAccounts,
    );
  }

  Future<Set<String>> _readDismissedAccounts(
    RegisteredCredentialKey key,
  ) async {
    final credentialStore = _credentialStore;
    if (credentialStore == null) {
      return const {};
    }
    final serialized = await credentialStore.read(key: key);
    if (serialized == null || serialized.trim().isEmpty) {
      return const {};
    }
    try {
      final decoded = jsonDecode(serialized);
      if (decoded is! Map<String, dynamic>) {
        await credentialStore.delete(key: key);
        return const {};
      }
      return decoded.entries
          .where((entry) => entry.value == true)
          .map((entry) => entry.key.trim().toLowerCase())
          .where((entry) => entry.isNotEmpty)
          .toSet();
    } on FormatException {
      await credentialStore.delete(key: key);
      return const {};
    }
  }

  Future<void> _writeDismissedAccounts({
    required RegisteredCredentialKey key,
    required Set<String> dismissedAccounts,
  }) async {
    final credentialStore = _credentialStore;
    if (credentialStore == null) {
      return;
    }
    final values = <String, bool>{
      for (final account in dismissedAccounts)
        if (account.trim().isNotEmpty) account.trim().toLowerCase(): true,
    };
    if (values.isEmpty) {
      await credentialStore.delete(key: key);
      return;
    }
    await credentialStore.write(key: key, value: jsonEncode(values));
  }

  Future<String?> _readStoredLoginJid() async {
    final credentialStore = _credentialStore;
    if (credentialStore == null) {
      return null;
    }
    final storedJid = await credentialStore.read(key: _storedLoginJidKey);
    return _normalizedAccountJid(storedJid);
  }

  Future<Map<String, dynamic>?> _legacyAccountSettingsJsonFor(
    String? accountJid,
  ) async {
    final legacyJson = await _matchingLegacyAccountSettingsJsonFor(accountJid);
    if (legacyJson == null) {
      return null;
    }
    _legacyAccountSettingsJson = null;
    return legacyJson;
  }

  Future<Map<String, dynamic>?> _matchingLegacyAccountSettingsJsonFor(
    String? accountJid,
  ) async {
    final legacyJson = _legacyAccountSettingsJson;
    if (legacyJson == null) {
      return null;
    }
    final normalizedAccountJid = _normalizedAccountJid(accountJid);
    if (normalizedAccountJid == null) {
      return null;
    }
    if (await _initialStoredLoginJid != normalizedAccountJid) {
      return null;
    }
    return Map<String, dynamic>.from(legacyJson);
  }

  Future<bool?> _legacyBackgroundMessagingPreference(String? accountJid) async {
    final normalizedAccountJid = _normalizedAccountJid(accountJid);
    if (normalizedAccountJid == null) {
      return null;
    }
    final preferences = await _readBackgroundMessagingPreferences();
    return preferences[normalizedAccountJid];
  }

  Future<Map<String, bool>> _readBackgroundMessagingPreferences() async {
    final credentialStore = _credentialStore;
    if (credentialStore == null) {
      return const {};
    }
    final serialized = await credentialStore.read(
      key: _backgroundMessagingPreferencesKey,
    );
    if (serialized == null || serialized.trim().isEmpty) {
      return const {};
    }
    try {
      final decoded = jsonDecode(serialized);
      if (decoded is! Map<String, dynamic>) {
        await credentialStore.delete(key: _backgroundMessagingPreferencesKey);
        return const {};
      }
      final preferences = <String, bool>{};
      for (final entry in decoded.entries) {
        final key = entry.key.trim().toLowerCase();
        final value = entry.value;
        if (key.isNotEmpty && value is bool) {
          preferences[key] = value;
        }
      }
      return preferences;
    } on FormatException {
      await credentialStore.delete(key: _backgroundMessagingPreferencesKey);
      return const {};
    }
  }

  Future<void> _writeBackgroundMessagingPreferences(
    Map<String, bool> preferences,
  ) async {
    final credentialStore = _credentialStore;
    if (credentialStore == null) {
      return;
    }
    final values = <String, bool>{
      for (final entry in preferences.entries)
        if (entry.key.trim().isNotEmpty)
          entry.key.trim().toLowerCase(): entry.value,
    };
    if (values.isEmpty) {
      await credentialStore.delete(key: _backgroundMessagingPreferencesKey);
      return;
    }
    await credentialStore.write(
      key: _backgroundMessagingPreferencesKey,
      value: jsonEncode(values),
    );
  }

  Future<void> _removeBackgroundMessagingPreference(String accountJid) async {
    final preferences = await _readBackgroundMessagingPreferences();
    if (!preferences.containsKey(accountJid)) {
      return;
    }
    await _writeBackgroundMessagingPreferences(
      Map<String, bool>.from(preferences)..remove(accountJid),
    );
  }

  Future<void> _removeDismissedAccount({
    required RegisteredCredentialKey key,
    required String accountJid,
  }) async {
    final accounts = await _readDismissedAccounts(key);
    if (!accounts.contains(accountJid)) {
      return;
    }
    await _writeDismissedAccounts(
      key: key,
      dismissedAccounts: Set<String>.from(accounts)..remove(accountJid),
    );
  }

  Future<void> _persistHydratedEnvelope() async {
    final json = toJson(state);
    if (json == null) {
      return;
    }
    await HydratedBloc.storage.write(storageToken, json);
  }

  @override
  Future<void> close() async {
    if (!_settingsWritesDetached.isCompleted) {
      _settingsWritesDetached.complete();
    }
    _pendingSettingsWrites.clear();
    _cancelFeedbackPromptTimer();
    _feedbackPromptLifecycleListener.dispose();
    _donationForeground = false;
    _pauseDonationClock(clearAccount: true);
    await _emailReadySubscription?.cancel();
    _emailReadySubscription = null;
    await _settingsSyncSubscription?.cancel();
    _settingsSyncSubscription = null;
    if (_ownsRecoveryClient) {
      _recoveryClient.close();
    }
    return super.close();
  }

  @override
  SettingsState? fromJson(Map<String, dynamic> json) {
    try {
      if (json.containsKey(_settingsEnvelopeBootstrapKey) ||
          json.containsKey(_settingsEnvelopeAccountsKey)) {
        return _fromEnvelopeJson(json);
      }
      final legacyState = _settingsStateFromStoredJson(json);
      _bootstrapState = _bootstrapStateFrom(legacyState).copyWith(
        unscheduledSidebarOrder: const [],
        reminderSidebarOrder: const [],
      );
      _accountSettingsJsonByKey.clear();
      _legacyAccountSettingsJson = Map<String, dynamic>.from(json);
      _deviceAppearanceMigrationPending = false;
      _deviceCalendarViewMigrationPending = false;
      return _bootstrapState;
    } catch (_) {
      _bootstrapState = _initialStateFor(
        _capability,
      ).copyWith(themeMode: .system, shadColor: .neutral);
      _accountSettingsJsonByKey.clear();
      _legacyAccountSettingsJson = null;
      _deviceAppearanceMigrationPending = false;
      _deviceCalendarViewMigrationPending = false;
      return _bootstrapState;
    }
  }

  SettingsState _fromEnvelopeJson(Map<String, dynamic> json) {
    _recipientDeliveryMode = RecipientDeliveryMode.values
        .where((mode) => mode.name == json[_recipientDeliveryModeKey])
        .singleOrNull;
    final modesByName = RecipientDeliveryMode.values.asNameMap();
    _conversationDeliveryModes.clear();
    for (final account in _mapFromJsonObject(
      json[_conversationDeliveryModesKey],
    ).entries) {
      final modes = <String, RecipientDeliveryMode>{};
      for (final entry in _mapFromJsonObject(account.value).entries) {
        if (modesByName[entry.value] case final mode?
            when entry.key.isNotEmpty) {
          modes[entry.key] = mode;
        }
      }
      if (modes.isNotEmpty) _conversationDeliveryModes[account.key] = modes;
    }
    final storedVersion = json[_settingsEnvelopeVersionKey];
    _deviceAppearanceMigrationPending =
        json[_settingsEnvelopeAppearanceMigrationKey] == true ||
        storedVersion is! int ||
        storedVersion < _settingsEnvelopeVersion;
    _deviceCalendarViewMigrationPending =
        json[_settingsEnvelopeCalendarViewMigrationKey] == true ||
        storedVersion is! int ||
        storedVersion < _settingsEnvelopeVersion;
    final bootstrapJson = _mapFromJsonObject(
      json[_settingsEnvelopeBootstrapKey],
    );
    _bootstrapState = _bootstrapStateFrom(
      _settingsStateFromStoredJson(bootstrapJson),
    );
    _accountSettingsJsonByKey
      ..clear()
      ..addAll(_accountsFromJson(json[_settingsEnvelopeAccountsKey]));
    _legacyAccountSettingsJson = null;
    if (!_deviceAppearanceMigrationPending) {
      _completeDeviceAppearanceMigration();
    }
    if (!_deviceCalendarViewMigrationPending) {
      _completeDeviceCalendarViewMigration();
    }
    return _bootstrapState;
  }

  Map<String, Map<String, dynamic>> _accountsFromJson(Object? value) {
    if (value is! Map) {
      return const {};
    }
    final accounts = <String, Map<String, dynamic>>{};
    for (final entry in value.entries) {
      final key = entry.key;
      if (key is! String || key.trim().isEmpty) {
        continue;
      }
      final accountJson = _mapFromJsonObject(entry.value);
      if (accountJson.isNotEmpty) {
        accounts[key] = accountJson;
      }
    }
    return accounts;
  }

  Map<String, dynamic> _mapFromJsonObject(Object? value) {
    if (value is! Map) {
      return <String, dynamic>{};
    }
    return <String, dynamic>{
      for (final entry in value.entries)
        if (entry.key is String) entry.key as String: entry.value,
    };
  }

  SettingsState _settingsStateFromStoredJson(Map<String, dynamic> json) {
    try {
      final migrated = Map<String, dynamic>.from(json);
      final alignmentKey = GlobalSettingId.messageAlignment.jsonKey!;
      if (!MessageAlignment.acceptsStoredValue(migrated[alignmentKey])) {
        migrated.remove(alignmentKey);
      }
      const keyMap = <String, String>{
        'themeMode': 'theme_mode',
        'shadColor': 'shad_color',
        'backgroundMessagingEnabled': 'background_messaging_enabled',
        'chatNotificationsMuted': 'chat_notifications_muted',
        'emailNotificationsMuted': 'email_notifications_muted',
        'notificationPreviewsEnabled': 'notification_previews_enabled',
        'chatReadReceipts': 'chat_read_receipts',
        'emailReadReceipts': 'email_read_receipts',
        'chatSendOnEnter': 'chat_send_on_enter',
        'emailSendOnEnter': 'email_send_on_enter',
        'emailSendConfirmationEnabled': 'email_send_confirmation_enabled',
        'indicateTyping': 'indicate_typing',
        'lowMotion': 'low_motion',
        'colorfulAvatars': 'colorful_avatars',
        'emailComposerWatermarkEnabled': 'email_composer_watermark_enabled',
        'hideCompletedScheduled': 'hide_completed_scheduled',
        'hideCompletedUnscheduled': 'hide_completed_unscheduled',
        'hideCompletedReminders': 'hide_completed_reminders',
        'hideCompletedCriticalPaths': 'hide_completed_critical_paths',
        'unscheduledSidebarOrder': 'unscheduled_sidebar_order',
        'reminderSidebarOrder': 'reminder_sidebar_order',
        'calendarTaskListSortMode': 'calendar_task_list_sort_mode',
        'messageTextSize': 'message_text_size',
        'autoLoadEmailImages': 'auto_load_email_images',
        'autoDownloadImages': 'auto_download_images',
        'autoDownloadVideos': 'auto_download_videos',
        'autoDownloadDocuments': 'auto_download_documents',
        'autoDownloadArchives': 'auto_download_archives',
      };
      for (final entry in keyMap.entries) {
        if (migrated.containsKey(entry.key) &&
            !migrated.containsKey(entry.value)) {
          migrated[entry.value] = migrated[entry.key];
        }
      }
      if (migrated.containsKey('attachment_auto_download_settings')) {
        const defaultState = SettingsState();
        final settings = migrated['attachment_auto_download_settings'];
        final parsed = settings is Map<Object?, Object?>
            ? settings
            : const <Object?, Object?>{};
        final imagesValue = parsed['images_enabled'];
        final videosValue = parsed['videos_enabled'];
        final documentsValue = parsed['documents_enabled'];
        final archivesValue = parsed['archives_enabled'];
        migrated['auto_download_images'] = imagesValue is bool
            ? imagesValue
            : defaultState.autoDownloadImages;
        migrated['auto_download_videos'] = videosValue is bool
            ? videosValue
            : defaultState.autoDownloadVideos;
        migrated['auto_download_documents'] = documentsValue is bool
            ? documentsValue
            : defaultState.autoDownloadDocuments;
        migrated['auto_download_archives'] = archivesValue is bool
            ? archivesValue
            : defaultState.autoDownloadArchives;
      }
      if (!migrated.containsKey('chat_read_receipts')) {
        if (migrated.containsKey('read_receipts')) {
          migrated['chat_read_receipts'] = migrated['read_receipts'];
        } else if (migrated.containsKey('readReceipts')) {
          migrated['chat_read_receipts'] = migrated['readReceipts'];
        }
      }
      if (!migrated.containsKey('chat_notifications_muted') ||
          !migrated.containsKey('email_notifications_muted')) {
        final muteValue = migrated['mute'];
        if (muteValue is bool) {
          migrated.putIfAbsent('chat_notifications_muted', () => muteValue);
          migrated.putIfAbsent('email_notifications_muted', () => muteValue);
        }
      }
      migrated.putIfAbsent(
        'background_messaging_enabled',
        () => _defaultBackgroundMessagingEnabled,
      );
      final zoneKey = GlobalSettingId.calendarTimeZone.jsonKey!;
      final storedZone = migrated[zoneKey];
      if (storedZone != null &&
          (storedZone is! String ||
              DisplayTimeZone.named(storedZone) == null)) {
        migrated.remove(zoneKey);
      }
      return SettingsState.fromJson(migrated);
    } catch (_) {
      return _initialStateFor(
        _capability,
      ).copyWith(themeMode: .system, shadColor: .neutral);
    }
  }

  @override
  Map<String, dynamic>? toJson(SettingsState state) {
    _persistVisibleState(state);
    return _settingsEnvelope();
  }

  Map<String, dynamic> _settingsEnvelope({String? hideDonationFor}) {
    return <String, dynamic>{
      _settingsEnvelopeVersionKey: _settingsEnvelopeVersion,
      if (_recipientDeliveryMode case final mode?)
        _recipientDeliveryModeKey: mode.name,
      if (_conversationDeliveryModes.isNotEmpty)
        _conversationDeliveryModesKey: {
          for (final account in _conversationDeliveryModes.entries)
            account.key: {
              for (final entry in account.value.entries)
                entry.key: entry.value.name,
            },
        },
      _settingsEnvelopeAppearanceMigrationKey:
          _deviceAppearanceMigrationPending,
      _settingsEnvelopeCalendarViewMigrationKey:
          _deviceCalendarViewMigrationPending,
      _settingsEnvelopeBootstrapKey: _bootstrapJsonFromState(_bootstrapState),
      _settingsEnvelopeAccountsKey: <String, Map<String, dynamic>>{
        for (final entry in _accountSettingsJsonByKey.entries)
          entry.key: entry.key == hideDonationFor
              ? _accountJsonFromState(
                  state.copyWith(donationPromptHidden: true),
                )
              : Map<String, dynamic>.from(entry.value),
      },
    };
  }
}

class FeedbackEmailCubit extends Cubit<FeedbackEmailState> {
  FeedbackEmailCubit({required EmailService emailService})
    : _emailService = emailService,
      super(const FeedbackEmailState()) {
    _successfulEmailSendSubscription = emailService.successfulEmailSendStream
        .where((success) => isFeedbackEmailAddress(success.recipientAddress))
        .listen(_handleSuccessfulEmailSend);
  }

  final EmailService _emailService;
  late final StreamSubscription<EmailSendSuccess>
  _successfulEmailSendSubscription;

  Future<bool> sendFeedback({
    required String accountAddress,
    required List<String> recipientAddresses,
    required String body,
    required String subject,
  }) async {
    if (state.sendStatus.isLoading) {
      return false;
    }
    emit(state.copyWith(sendStatus: RequestStatus.loading));
    try {
      final result = await _emailService.sendToAddress(
        accountAddress: accountAddress,
        address: recipientAddresses.single,
        body: body,
        subject: subject,
      );
      if (result is! EmailSubmissionAccepted) {
        emit(state.copyWith(sendStatus: RequestStatus.failure));
        return false;
      }
      return true;
    } on DeltaChatException {
      emit(state.copyWith(sendStatus: RequestStatus.failure));
      return false;
    } on EmailProvisioningException {
      emit(state.copyWith(sendStatus: RequestStatus.failure));
      return false;
    } on EmailServiceException {
      emit(state.copyWith(sendStatus: RequestStatus.failure));
      return false;
    } finally {
      if (state.sendStatus.isLoading) {
        emit(state.copyWith(sendStatus: RequestStatus.none));
      }
    }
  }

  void _handleSuccessfulEmailSend(EmailSendSuccess success) {
    emit(
      state.copyWith(
        lastSuccess: success,
        successRevision: state.successRevision + 1,
      ),
    );
  }

  @override
  Future<void> close() async {
    await _successfulEmailSendSubscription.cancel();
    return super.close();
  }
}
