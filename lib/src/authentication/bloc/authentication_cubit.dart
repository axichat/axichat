// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'package:axichat/src/hosted_account/hosted_account_service.dart';
import 'package:axichat/src/common/hosted_endpoint_config.dart';

import 'package:delta_ffi/delta_safe.dart' show DeltaAuthenticationOutcome;

import 'package:axichat/src/common/startup/android_messaging_runtime.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:axichat/src/authentication/password_safety.dart';
import 'package:axichat/src/common/anti_abuse_sync.dart';
import 'package:axichat/main.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/authentication_validation.dart';
import 'package:axichat/src/common/app_owned_storage.dart';
import 'package:axichat/src/common/async_queue.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/fire_and_forget.dart';
import 'package:axichat/src/common/foreground_runtime_controller.dart';
import 'package:axichat/src/common/generate_random.dart';
import 'package:axichat/src/common/startup/auth_bootstrap.dart';
import 'package:axichat/src/demo/demo_mode.dart';
import 'package:axichat/src/email/models/email_account.dart';
import 'package:axichat/src/email/models/email_provider.dart';
import 'package:axichat/src/email/service/delta_chat_exception.dart';
import 'package:axichat/src/authentication/bloc/email_provisioning_client.dart'
    as provisioning;
import 'package:axichat/src/email/service/email_service.dart';
import 'package:axichat/src/email/models/email_sync_state.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/storage/credential_store.dart';
import 'package:axichat/src/storage/saved_login_store.dart';
import 'package:axichat/src/storage/hive_extensions.dart';
import 'package:axichat/src/xmpp/linked/linked_xmpp_account_service.dart';
import 'package:axichat/src/xmpp/xmpp_service.dart';
import 'package:bloc/bloc.dart';
import 'package:crypto/crypto.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';
import 'package:xml/xml.dart';

part 'authentication_state.dart';

sealed class AuthMessage extends Equatable {
  const AuthMessage();
}

final class AuthKeyMessage extends AuthMessage {
  const AuthKeyMessage(this.key);

  final AuthMessageKey key;

  @override
  List<Object?> get props => [key];
}

final class AuthBackoffMessage extends AuthMessage {
  const AuthBackoffMessage(this.remainingSeconds);

  final int remainingSeconds;

  @override
  List<Object?> get props => [remainingSeconds];
}

final class AuthRawMessage extends AuthMessage {
  const AuthRawMessage(this.text);

  final String text;

  @override
  List<Object?> get props => [text];
}

enum AuthMessageKey {
  enableXmppOrSmtp,
  usernamePasswordMismatch,
  storedCredentialsOutdated,
  missingDatabaseSecrets,
  invalidCredentials,
  invalidAccountAddress,
  invalidSignupUsername,
  passwordRequired,
  passwordTooLong,
  invalidEndpoint,
  genericError,
  connectionUnavailable,
  storageLocked,
  emailServerUnreachable,
  emailSetupFailed,
  emailPasswordMissing,
  emailAuthFailed,
  signupCustomEndpointRequired,
  signupContactAdmin,
  signupFailedTryAgain,
  passwordMismatch,
  passwordChangeDisabled,
  passwordChangeEmailNotReady,
  passwordChangeEmailRecoveryRequired,
  passwordChangeRejected,
  passwordChangeFailed,
  passwordChangeSuccess,
  passwordChangeReconnectPending,
  passwordIncorrect,
  accountNotFound,
  accountAlreadyExists,
  accountDeletionDisabled,
  accountDeletionFailed,
  selfHostedAccountDeletionFailed,
  enableEmailForDeletion,
  accountRepairRequired,
  idempotencyConflict,
  rateLimited,
  deviceOnlyPasswordUnavailable,
  demoModeFailed,
  credentialStorageUnavailable,
  loginCredentialsStorageFailed,
  linkedXmppCredentialsStorageFailed,
}

extension AuthMessageLocalization on AuthMessage {
  String resolve(AppLocalizations l10n) {
    return switch (this) {
      AuthKeyMessage(:final key) => key.resolve(l10n),
      AuthBackoffMessage(:final remainingSeconds) => l10n.authLoginBackoff(
        remainingSeconds,
      ),
      AuthRawMessage(:final text) => text,
      AuthLocalCleanup(:final jid, :final waitingForShutdown) =>
        waitingForShutdown
            ? '${l10n.authLocalCleanup(jid)}\n${l10n.notificationsRestartTitle}'
            : l10n.authLocalCleanup(jid),
    };
  }
}

extension AuthMessageKeyLocalization on AuthMessageKey {
  String resolve(AppLocalizations l10n) => switch (this) {
    AuthMessageKey.enableXmppOrSmtp => l10n.authEnableXmppOrSmtp,
    AuthMessageKey.usernamePasswordMismatch =>
      l10n.authUsernamePasswordMismatch,
    AuthMessageKey.storedCredentialsOutdated =>
      l10n.authStoredCredentialsOutdated,
    AuthMessageKey.missingDatabaseSecrets => l10n.authMissingDatabaseSecrets,
    AuthMessageKey.invalidCredentials => l10n.authInvalidCredentials,
    AuthMessageKey.invalidAccountAddress => l10n.jidInputInvalid,
    AuthMessageKey.invalidSignupUsername => l10n.authUsernameRules,
    AuthMessageKey.passwordRequired => l10n.authPasswordRequired,
    AuthMessageKey.passwordTooLong => l10n.authPasswordMaxLength(
      passwordMaxLength,
    ),
    AuthMessageKey.invalidEndpoint => l10n.emailSetupInvalidSettings,
    AuthMessageKey.genericError => l10n.authGenericError,
    AuthMessageKey.connectionUnavailable => l10n.authConnectionUnavailable,
    AuthMessageKey.storageLocked => l10n.authStorageLocked,
    AuthMessageKey.emailServerUnreachable => l10n.authEmailServerUnreachable,
    AuthMessageKey.emailSetupFailed => l10n.authEmailSetupFailed,
    AuthMessageKey.emailPasswordMissing => l10n.authEmailPasswordMissing,
    AuthMessageKey.emailAuthFailed => l10n.authEmailAuthFailed,
    AuthMessageKey.signupCustomEndpointRequired =>
      l10n.signupCustomEndpointRequired,
    AuthMessageKey.signupContactAdmin => l10n.signupContactAdmin,
    AuthMessageKey.signupFailedTryAgain => l10n.signupFailedTryAgain,
    AuthMessageKey.passwordMismatch => l10n.authPasswordMismatch,
    AuthMessageKey.passwordChangeDisabled => l10n.authPasswordChangeDisabled,
    AuthMessageKey.passwordChangeEmailNotReady =>
      l10n.authPasswordChangeEmailNotReady,
    AuthMessageKey.passwordChangeEmailRecoveryRequired =>
      l10n.emailSetupRecoveryRequired,
    AuthMessageKey.passwordChangeRejected => l10n.authPasswordChangeRejected,
    AuthMessageKey.passwordChangeFailed => l10n.authPasswordChangeFailed,
    AuthMessageKey.passwordChangeSuccess => l10n.authPasswordChangeSuccess,
    AuthMessageKey.passwordChangeReconnectPending =>
      l10n.authPasswordChangeReconnectPending,
    AuthMessageKey.passwordIncorrect => l10n.authPasswordIncorrect,
    AuthMessageKey.accountNotFound => l10n.authAccountNotFound,
    AuthMessageKey.accountAlreadyExists => l10n.authAccountAlreadyExists,
    AuthMessageKey.accountDeletionDisabled => l10n.authAccountDeletionDisabled,
    AuthMessageKey.accountDeletionFailed => l10n.authAccountDeletionFailed,
    AuthMessageKey.selfHostedAccountDeletionFailed =>
      l10n.authSelfHostedAccountDeletionNotice,
    AuthMessageKey.enableEmailForDeletion => l10n.authEnableEmailForDeletion,
    AuthMessageKey.accountRepairRequired => l10n.authAccountRepairRequired,
    AuthMessageKey.idempotencyConflict => l10n.authIdempotencyConflict,
    AuthMessageKey.rateLimited => l10n.authRateLimited,
    AuthMessageKey.deviceOnlyPasswordUnavailable =>
      l10n.authDeviceOnlyPasswordUnavailable,
    AuthMessageKey.demoModeFailed => l10n.authDemoModeFailed,
    AuthMessageKey.credentialStorageUnavailable =>
      defaultTargetPlatform == TargetPlatform.linux
          ? l10n.authLinuxKeyringUnavailable
          : l10n.authCredentialStorageUnavailable,
    AuthMessageKey.loginCredentialsStorageFailed =>
      l10n.authLoginCredentialsStorageFailed,
    AuthMessageKey.linkedXmppCredentialsStorageFailed =>
      l10n.linkedXmppCredentialStorageError,
  };
}

enum LogoutSeverity {
  auto,
  normal;

  bool get isAuto => this == auto;

  bool get isNormal => this == normal;
}

enum _AuthenticationSessionEndReason {
  lifecycleShutdown,
  automaticLogout,
  explicitLogout,
  xmppAuthenticationFailure,
  emailAuthenticationFailure;

  LogoutSeverity get severity => switch (this) {
    explicitLogout => LogoutSeverity.normal,
    lifecycleShutdown ||
    automaticLogout ||
    xmppAuthenticationFailure ||
    emailAuthenticationFailure => LogoutSeverity.auto,
  };

  bool get isFailure =>
      this == xmppAuthenticationFailure || this == emailAuthenticationFailure;
}

final class AuthLocalCleanup extends AuthMessage {
  const AuthLocalCleanup(this.jid, {this.waitingForShutdown = false});

  final String jid;
  final bool waitingForShutdown;

  @override
  List<Object?> get props => [jid, waitingForShutdown];
}

Never _terminateCurrentProcess() => exit(0);

class AuthenticationCubit extends Cubit<AuthenticationState> {
  AuthenticationCubit({
    required CredentialStore credentialStore,
    required LogoutBarrierStore logoutBarrierStore,
    required bool credentialStorageAvailable,
    required XmppService xmppService,
    HostedAccountService? hostedAccountService,
    LinkedXmppAccountService? linkedXmppAccountService,
    EmailService? emailService,
    ForegroundRuntimeController? foregroundRuntimeController,
    http.Client? httpClient,
    provisioning.EmailProvisioningClient? emailProvisioningClient,
    AuthenticationState? initialState,
    EndpointConfig? initialEndpointConfig,
    Duration authRequestTimeout = const Duration(minutes: 1),
    Duration xmppReconnectPauseDelay = const Duration(minutes: 1),
    Future<bool> Function()? readStickyReconnectBackgroundPreference,
    Future<void> Function(String accountJid)? beforeXmppConnect,
    Future<bool> Function(String accountJid)? beforeStoredLogin,
    void Function()? checkStoredLoginCurrent,
    bool Function()? isBackgroundRestore,
    Future<void> Function(String accountJid, EndpointConfig config)?
    onLocalSessionReady,
    Future<void> Function(String accountJid)? cancelAccountNotifications,
    Future<void> Function(bool restored)? onLoginFinished,
    bool preserveSessionOnDetach = false,
    void Function()? terminateProcess,
    Future<void> Function({
      required String accountJid,
      String? databasePrefix,
      String? databasePassphrase,
    })?
    accountLocalDataCleanup,
  }) : _credentialStore = credentialStore,
       _hostedAccountService = hostedAccountService,
       _logoutBarrierStore = logoutBarrierStore,
       _credentialStorageAvailable = credentialStorageAvailable,
       _xmppService = xmppService,
       _linkedXmppAccountService = linkedXmppAccountService,
       _availableEmailService = emailService,
       _emailService = emailService,
       _foregroundRuntimeController = foregroundRuntimeController,
       _authRequestTimeout = authRequestTimeout,
       _xmppReconnectPauseDelay = xmppReconnectPauseDelay,
       _readStickyReconnectBackgroundPreference =
           readStickyReconnectBackgroundPreference,
       _beforeXmppConnect = beforeXmppConnect,
       _beforeStoredLogin = beforeStoredLogin,
       _checkStoredLoginCurrent = checkStoredLoginCurrent,
       _isBackgroundRestore = isBackgroundRestore,
       _onLocalSessionReady = onLocalSessionReady,
       _cancelAccountNotifications = cancelAccountNotifications,
       _onLoginFinished = onLoginFinished,
       _preserveSessionOnDetach = preserveSessionOnDetach,
       _terminateProcess = terminateProcess ?? _terminateCurrentProcess,
       _accountLocalDataCleanup = accountLocalDataCleanup,
       super(initialState ?? const AuthenticationNone()) {
    _ownedHttpClient = httpClient == null ? http.Client() : null;
    _httpClient = httpClient ?? _ownedHttpClient!;
    _injectedEmailProvisioningClient = emailProvisioningClient;
    final initialConfig =
        initialState?.config ?? initialEndpointConfig ?? const EndpointConfig();
    _handleEndpointConfigUpdated(initialConfig);
    _lifecycleListener = AppLifecycleListener(
      onShow: () {
        fireAndForget(
          () => _handleLifecycleResume(
            'onShow',
            emailRecovery: _EmailReconnectRecovery.foregroundResume,
          ),
          operationName: 'AuthenticationCubit.handleLifecycleResume',
          loggerName: 'AuthenticationCubit',
        );
      },
      onDetach: _handleLifecycleDetach,
      onStateChange: (lifeCycleState) async {
        _latestLifecycleState = lifeCycleState;
        _syncXmppReconnectPauseTimer();
        _log.info(
          'Lifecycle state changed: state=$lifeCycleState '
          'xmppConnected=${_xmppService.connected} '
          'xmppHasSettings=${_xmppService.hasConnectionSettings} '
          'foregroundActive=${foregroundServiceActive.value} '
          'stickyAuth=${state.allowsAuthenticatedOperations}',
        );
        await _xmppService.setClientState(
          state.allowsAuthenticatedOperations &&
              (lifeCycleState == AppLifecycleState.resumed ||
                  lifeCycleState == AppLifecycleState.inactive),
        );
        await _linkedXmppAccountService?.setForeground(
          _linkedXmppSessionsShouldRun(lifeCycleState),
        );
      },
    );
    _connectivitySubscription = xmppService.connectivityStream
        .asyncMap((connectionState) async {
          if (connectionState == ConnectionState.connected) {
            await _triggerEmailReconnect();
          }
          return connectionState;
        })
        .listen((_) {});
    _xmppAuthenticationFailureSubscription = xmppService
        .authenticationFailureStream
        .asyncMap(_handleXmppAuthenticationFailure)
        .listen((_) {});
    _foregroundListener = _handleForegroundServiceActiveChanged;
    foregroundServiceActive.addListener(_foregroundListener!);
    final emailService = _emailService;
    if (emailService != null) {
      _emailAuthFailureSubscription = _listenToEmailAuthFailures(emailService);
      _attachExternalEmailAccountSubscriptions(emailService);
      _attachXmppAntiAbuseSubscriptions(emailService);
    }
    if (_credentialStorageAvailable) {
      if (state.allowsAuthenticatedOperations) {
        unawaited(_restorePasswordSkippedMode());
      }
      _signupMigration = _migrateLegacySignupData();
    }
    if (kEnableDemoChats) unawaited(login());
  }

  final _log = Logger('AuthenticationCubit');
  final HostedAccountService? _hostedAccountService;
  final ForegroundRuntimeController? _foregroundRuntimeController;

  static const Duration _logoutCleanupTimeout = Duration(seconds: 5);
  static const String _registerBodyKeyUsername = 'username';
  static const String _registerBodyKeyHost = 'host';
  static const String _registerBodyKeyPassword = 'password';
  static const String _registerBodyKeyPassword2 = 'password2';
  static const String _registerBodyKeyPasswordOld = 'passwordold';
  static const String _registerBodyKeyPasswordOldLegacy = 'oldpassword';

  Uri get registrationUrl => _buildRegistrationUrl();

  final jidStorageKey = CredentialStore.registerKey('jid');
  final passwordStorageKey = CredentialStore.registerKey('password');
  final passwordPreHashedStorageKey = CredentialStore.registerKey(
    'password_prehashed_v1',
  );
  final passwordSkippedStorageKey = CredentialStore.registerKey(
    'password_skipped_v1',
  );
  final skippedPasswordRawStorageKey = CredentialStore.registerKey(
    'skipped_password_raw_v1',
  );
  final rememberMeChoiceKey = rememberMeChoiceCredentialKey();
  final authTransactionStorageKey = CredentialStore.registerKey(
    'auth_transaction_v1',
  );
  final partialUnregisterJidKey = CredentialStore.registerKey(
    'partial_unregister_jid_v1',
  );
  final partialUnregisterDatabasePrefixKey = CredentialStore.registerKey(
    'partial_unregister_database_prefix_v1',
  );

  final CredentialStore _credentialStore;
  final LogoutBarrierStore _logoutBarrierStore;
  final bool _credentialStorageAvailable;
  FutureOr<bool> _signupMigration = true;
  final XmppService _xmppService;
  final LinkedXmppAccountService? _linkedXmppAccountService;
  final EmailService? _availableEmailService;
  EmailService? _emailService;
  final _emailActivation = AsyncQueue();
  late final http.Client _httpClient;
  late final http.Client? _ownedHttpClient;
  late final provisioning.EmailProvisioningClient?
  _injectedEmailProvisioningClient;
  late provisioning.EmailProvisioningClient _emailProvisioningClient;
  EmailProvisioningException? _lastEmailProvisioningError;
  StreamSubscription<ConnectionState>? _connectivitySubscription;
  StreamSubscription<void>? _xmppAuthenticationFailureSubscription;
  StreamSubscription<void>? _emailAuthFailureSubscription;
  StreamSubscription<ExternalEmailAccountsSnapshot>?
  _externalEmailAccountsSubscription;
  StreamSubscription<List<String>>? _emailHistoryImportAccountsSubscription;
  StreamSubscription<EmailBlocklistSyncUpdate>? _addressBlockSyncSubscription;
  VoidCallback? _foregroundListener;
  _AuthTransaction? _authTransaction;
  _AxiV1PasswordChangeRequest? _hostedPasswordChangeRequest;
  String? _hostedPasswordChangeIdempotencyKey;
  _DeleteRequest? _hostedDelete;
  var _passwordWasSkipped = false;

  bool get passwordWasSkipped => _passwordWasSkipped;

  void _invalidateEmailReconnectGeneration() {
    _emailReconnectGeneration += 1;
  }

  bool _emailReconnectGenerationIsCurrent(int? generation) =>
      generation == null || generation == _emailReconnectGeneration;

  Completer<void>? _deferredEmailProvisioningCompleter;
  Future<void>? _activeLifecycleResume;
  int _emailReconnectGeneration = 0;
  int _failedLoginAttempts = 0;
  DateTime? _loginBackoffUntil;
  final AsyncQueue _emailProvisioningRecoveryQueue = AsyncQueue();
  DateTime? _lastEmailProvisioningRecoveryAt;
  _AuthenticationAttempt? _activeAuthenticationAttempt;
  bool _startupAutologinPaused = false;

  Completer<void>? get _activeLoginCompletion =>
      _activeAuthenticationAttempt?.completion;
  final Duration _authRequestTimeout;
  final Duration _xmppReconnectPauseDelay;
  final Future<bool> Function()? _readStickyReconnectBackgroundPreference;
  final Future<void> Function(String accountJid)? _beforeXmppConnect;
  final Future<bool> Function(String accountJid)? _beforeStoredLogin;
  final void Function()? _checkStoredLoginCurrent;
  final bool Function()? _isBackgroundRestore;

  final Future<void> Function(String accountJid, EndpointConfig config)?
  _onLocalSessionReady;
  final Future<void> Function(String accountJid)? _cancelAccountNotifications;
  final Future<void> Function(bool restored)? _onLoginFinished;
  final bool _preserveSessionOnDetach;
  Future<bool>? _hostShutdown;
  final void Function() _terminateProcess;
  final Future<void> Function({
    required String accountJid,
    String? databasePrefix,
    String? databasePassphrase,
  })?
  _accountLocalDataCleanup;
  DateTime? _notificationPermissionDetachAllowanceExpiresAt;
  Timer? _xmppReconnectPauseTimer;
  AppLifecycleState? _latestLifecycleState;

  late final AppLifecycleListener _lifecycleListener;

  EndpointConfig get endpointConfig => state.config;

  void _completeActiveLogin(_AuthenticationAttempt attempt) {
    if (!identical(_activeAuthenticationAttempt, attempt)) return;
    _activeAuthenticationAttempt = null;
    attempt.cancel();
    attempt.completion.complete();
  }

  PrincipalSessionAccess get _currentSessionAccess => switch (state) {
    AuthenticationComplete(:final sessionAccess) => sessionAccess,
    _ => throw StateError('An authenticated principal session is required.'),
  };

  SavedLoginAvailability get _currentSavedLoginAvailability => switch (state) {
    AuthenticationComplete(:final savedLoginAvailability) =>
      savedLoginAvailability,
    _ => throw StateError('An authenticated principal session is required.'),
  };

  Future<void> _runAuthenticationAttempt(
    Future<void> Function(_AuthenticationAttempt attempt) operation, {
    required bool backgroundOnly,
  }) async {
    final pending = _activeAuthenticationAttempt;
    if (pending != null) {
      await pending.completion.future;
      return;
    }
    final attempt = _AuthenticationAttempt(backgroundOnly: backgroundOnly);
    _activeAuthenticationAttempt = attempt;
    try {
      try {
        await operation(attempt);
      } on BackgroundRestoreCancelled {
        await _cancelOwnedAuthentication(attempt);
        await _onLoginFinished?.call(false);
      }
      if (!identical(_activeAuthenticationAttempt, attempt)) return;
      final rejection = attempt.rejection;
      if (rejection != null) {
        if (state case AuthenticationLogInInProgress(
          usingStoredCredentials: true,
        )) {
          await _suppressStoredAutologin();
        }
        if (state is AuthenticationInProgress ||
            state is AuthenticationFailure) {
          _emitSubmissionFailure(
            rejection,
            config: endpointConfig,
            fromSignup: switch (state) {
              AuthenticationSignUpInProgress() ||
              AuthenticationLogInInProgress(fromSignup: true) => true,
              _ => false,
            },
          );
        }
      } else if (attempt.cancelled.isCompleted &&
          state is AuthenticationInProgress &&
          state is! AuthenticationSessionEnding) {
        _completeActiveLogin(attempt);
        _emit(AuthenticationNone(config: endpointConfig));
      }
    } finally {
      _completeActiveLogin(attempt);
    }
  }

  Future<bool> suspendForHostShutdown({required bool Function() hasActivity}) =>
      _hostShutdown ??= _suspendForHostShutdown(hasActivity).whenComplete(() {
        _hostShutdown = null;
      });

  Future<bool> _suspendForHostShutdown(bool Function() hasActivity) async {
    await _activeLoginCompletion?.future;
    if (hasActivity()) return false;
    _invalidateEmailReconnectGeneration();
    _xmppReconnectPauseTimer?.cancel();
    await _activeLifecycleResume;
    await _deferredEmailProvisioningCompleter?.future;
    if (hasActivity()) return false;
    await _linkedXmppAccountService?.deactivate();
    await _emailService?.stop();
    await _xmppService.suspendBackgroundRuntime();
    if (hasActivity() && state is AuthenticationComplete) {
      await _runLifecycleResume(
        source: 'activity attached during runtime shutdown',
        emailRecovery: _EmailReconnectRecovery.foregroundResume,
      );
      await _activateLinkedXmppAccounts(state as AuthenticationComplete);
      return false;
    }
    return !hasActivity();
  }

  void beginNotificationPermissionDetachAllowance() {
    _notificationPermissionDetachAllowanceExpiresAt = DateTime.now().add(
      _notificationPermissionDetachAllowanceDuration,
    );
  }

  void endNotificationPermissionDetachAllowance() {
    _notificationPermissionDetachAllowanceExpiresAt = null;
  }

  Future<void> updateEndpointConfig(EndpointConfig config) async {
    _handleEndpointConfigUpdated(config);
    await _activateEmailFor(config);
  }

  Future<void> _activateEmailFor(EndpointConfig config) => _emailActivation.run(
    () =>
        _updateEmailService(config.smtpEnabled ? _availableEmailService : null),
  );

  Future<void> _updateEmailService(EmailService? emailService) async {
    if (identical(_emailService, emailService)) return;
    await _emailAuthFailureSubscription?.cancel();
    _emailAuthFailureSubscription = null;
    await _externalEmailAccountsSubscription?.cancel();
    _externalEmailAccountsSubscription = null;
    await _emailHistoryImportAccountsSubscription?.cancel();
    _emailHistoryImportAccountsSubscription = null;
    await _cancelXmppAntiAbuseSubscriptions();
    _emailService = emailService;
    if (emailService != null) {
      _emailAuthFailureSubscription = _listenToEmailAuthFailures(emailService);
      _attachExternalEmailAccountSubscriptions(emailService);
      _attachXmppAntiAbuseSubscriptions(emailService);
    } else {
      _replaceExternalEmailAccountManagement(
        const ExternalEmailAccountManagementState(),
      );
    }
  }

  void _attachExternalEmailAccountSubscriptions(EmailService emailService) {
    _replaceExternalEmailAccountManagement(
      ExternalEmailAccountManagementState(
        accounts: emailService.externalAccounts,
        externalSendingAvailable: emailService.externalEmailSendingAvailable,
        backfillingAddresses: emailService.existingHistoryImportAccounts,
      ),
    );
    _externalEmailAccountsSubscription = emailService.externalAccountsStream
        .listen((accounts) {
          final current = _externalEmailAccountManagement;
          if (current == null) return;
          _replaceExternalEmailAccountManagement(
            current.copyWith(
              actionAddress: current.actionAddress,
              accounts: accounts,
              externalSendingAvailable:
                  emailService.externalEmailSendingAvailable,
            ),
          );
        });
    _emailHistoryImportAccountsSubscription = emailService
        .existingHistoryImportAccountsStream
        .listen((addresses) {
          final current = _externalEmailAccountManagement;
          if (current == null) return;
          _replaceExternalEmailAccountManagement(
            current.copyWith(
              actionAddress: current.actionAddress,
              backfillingAddresses: addresses,
            ),
          );
        });
  }

  ExternalEmailAccountManagementState? get _externalEmailAccountManagement =>
      switch (state) {
        AuthenticationComplete(:final externalEmailAccounts) =>
          externalEmailAccounts,
        _ => null,
      };

  void _replaceExternalEmailAccountManagement(
    ExternalEmailAccountManagementState management,
  ) {
    final current = state;
    if (current is! AuthenticationComplete) return;
    emit(current.copyWithExternalEmailAccounts(management));
  }

  Future<bool> connectExternalEmailAccount({
    required String address,
    required String appPassword,
    String? correctingAddress,
    ExternalEmailSettings? settings,
    String? outgoingPassword,
  }) => _runExternalEmailAccountAction(
    action: ExternalEmailAccountAction.connecting,
    address: address,
    operation: (emailService, normalizedAddress, onTimeout) =>
        emailService.connectExternalAccount(
          address: normalizedAddress,
          correctingAddress: correctingAddress,
          appPassword: appPassword,
          settings: settings,
          outgoingPassword: outgoingPassword,
          onTimeout: onTimeout,
        ),
  );

  Future<bool> updateExternalEmailAccountPassword({
    required String address,
    required String appPassword,
    ExternalEmailSettings? settings,
    String? outgoingPassword,
  }) => _runExternalEmailAccountAction(
    action: ExternalEmailAccountAction.updatingPassword,
    address: address,
    operation: (emailService, normalizedAddress, onTimeout) =>
        emailService.updateExternalAccountPassword(
          address: normalizedAddress,
          appPassword: appPassword,
          settings: settings,
          outgoingPassword: outgoingPassword,
          onTimeout: onTimeout,
        ),
  );

  Future<String?> readExternalEmailSenderName(String address) {
    final emailService = _emailService;
    if (emailService == null || _externalEmailAccountManagement == null) {
      throw ExternalEmailAccountFailure.unavailable;
    }
    return emailService.readExternalAccountSenderName(address);
  }

  Future<bool> updateExternalEmailSenderName({
    required String address,
    required String? displayName,
  }) => _runExternalEmailAccountAction(
    action: ExternalEmailAccountAction.updatingSenderName,
    address: address,
    operation: (emailService, normalizedAddress, onTimeout) =>
        emailService.updateExternalAccountSenderName(
          address: normalizedAddress,
          displayName: displayName,
          onTimeout: onTimeout,
        ),
  );

  Future<bool> removeExternalEmailAccount(String address) =>
      _runExternalEmailAccountAction(
        action: ExternalEmailAccountAction.removing,
        address: address,
        operation: (emailService, normalizedAddress, onTimeout) => emailService
            .removeExternalAccount(normalizedAddress, onTimeout: onTimeout),
      );

  Future<bool>? _externalEmailActionTask;

  Future<bool> _runExternalEmailAccountAction({
    required ExternalEmailAccountAction action,
    required String address,
    required Future<void> Function(EmailService, String, void Function())
    operation,
  }) async {
    if (_externalEmailActionTask != null) return false;
    final task = _executeExternalEmailAccountAction(
      action: action,
      address: address,
      operation: operation,
    );
    _externalEmailActionTask = task;
    try {
      return await task;
    } finally {
      if (identical(_externalEmailActionTask, task)) {
        _externalEmailActionTask = null;
      }
    }
  }

  Future<bool> _executeExternalEmailAccountAction({
    required ExternalEmailAccountAction action,
    required String address,
    required Future<void> Function(EmailService, String, void Function())
    operation,
  }) async {
    final emailService = _emailService;
    final management = _externalEmailAccountManagement;
    final normalizedAddress = normalizedAddressValue(address);
    if (emailService == null || management == null) {
      return false;
    }
    if (normalizedAddress == null) {
      _replaceExternalEmailAccountManagement(
        management.copyWith(
          actionAddress: null,
          action: ExternalEmailAccountAction.idle,
          failure: ExternalEmailAccountFailure.invalidAddress,
        ),
      );
      return false;
    }
    _replaceExternalEmailAccountManagement(
      management.copyWith(
        action: action,
        actionAddress: normalizedAddress,
        clearFailure: true,
      ),
    );
    final generation = _emailReconnectGeneration;
    try {
      await operation(emailService, normalizedAddress, () {
        if (!_emailReconnectGenerationIsCurrent(generation)) return;
        final current = _externalEmailAccountManagement;
        if (current != null) {
          _replaceExternalEmailAccountManagement(
            current.copyWith(
              actionAddress: current.actionAddress,
              failure: ExternalEmailAccountFailure.recoveryRequired,
            ),
          );
        }
      });
      if (!_emailReconnectGenerationIsCurrent(generation)) return false;
      final current = _externalEmailAccountManagement;
      if (current != null) {
        _replaceExternalEmailAccountManagement(
          current.copyWith(
            actionAddress: null,
            accounts: emailService.externalAccounts,
            externalSendingAvailable:
                emailService.externalEmailSendingAvailable,
            action: ExternalEmailAccountAction.idle,
            clearFailure: true,
          ),
        );
        if (action == ExternalEmailAccountAction.connecting) {
          _xmppService.requestMessageCollectionsRefreshAfterLink();
        }
      }
      return true;
    } on ExternalEmailAccountFailure catch (failure) {
      if (!_emailReconnectGenerationIsCurrent(generation)) return false;
      final current = _externalEmailAccountManagement;
      if (current != null) {
        _replaceExternalEmailAccountManagement(
          current.copyWith(
            actionAddress: null,
            accounts: emailService.externalAccounts,
            externalSendingAvailable:
                emailService.externalEmailSendingAvailable,
            action: ExternalEmailAccountAction.idle,
            failure: failure,
          ),
        );
      }
      return false;
    }
  }

  StreamSubscription<void> _listenToEmailAuthFailures(
    EmailService emailService,
  ) => emailService.authFailureStream
      .asyncMap((failure) => _handleEmailAuthFailure(failure))
      .listen((_) {});

  void _attachXmppAntiAbuseSubscriptions(EmailService emailService) {
    _addressBlockSyncSubscription = _xmppService.addressBlockSyncUpdateStream
        .listen((update) {
          if (update.origin.isLocal) {
            return;
          }
          Future<void>(() async {
            try {
              await emailService.applyEmailBlocklistSyncUpdate(update);
            } on Exception catch (error, stackTrace) {
              _log.fine(
                'Failed to apply address block sync update from XMPP stream.',
                error,
                stackTrace,
              );
            }
          });
        });
  }

  Future<void> _cancelXmppAntiAbuseSubscriptions() async {
    await _addressBlockSyncSubscription?.cancel();
    _addressBlockSyncSubscription = null;
  }

  void _configureEndpointDependencies(EndpointConfig config) {
    _emailProvisioningClient = _provisioningClientFor(config);
    _emailService?.updateEndpointConfig(config);
  }

  void _handleEndpointConfigUpdated(EndpointConfig config) {
    _configureEndpointDependencies(config);
    emit(state.copyWithConfig(config));
    _syncXmppReconnectPauseTimer();
  }

  Uri? _tryParseEmailProvisioningBaseUrl(String? value) {
    final candidate = value?.trim() ?? '';
    if (candidate.isEmpty) {
      return null;
    }
    try {
      final uri = Uri.parse(candidate);
      if (uri.scheme.isEmpty || uri.host.isEmpty) {
        return null;
      }
      return uri;
    } on FormatException {
      throw const FormatException('Invalid email provisioning endpoint.');
    }
  }

  Uri? _resolveEmailProvisioningBaseUrl(EndpointConfig config) {
    final override = _tryParseEmailProvisioningBaseUrl(
      config.emailProvisioningBaseUrl,
    );
    if (override != null) {
      return override;
    }
    final domain = config.domain.trim().toLowerCase();
    if (domain.isEmpty || EndpointConfig(domain: domain).isAxiImDomain) {
      return null;
    }
    const provisioningPort = 8443;
    return Uri(scheme: 'https', host: domain, port: provisioningPort);
  }

  provisioning.EmailProvisioningClient _provisioningClientFor(
    EndpointConfig config,
  ) =>
      _injectedEmailProvisioningClient ??
      provisioning.EmailProvisioningClient.fromEnvironment(
        baseUrlOverride: _resolveEmailProvisioningBaseUrl(config),
        publicTokenOverride: config.isAxiImDomain
            ? null
            : config.emailProvisioningPublicToken ?? '',
        httpClient: _httpClient,
      );

  String _resolveAuthApiScheme(EndpointConfig config) {
    const httpsScheme = 'https';
    const httpScheme = 'http';
    if (kReleaseMode) {
      return httpsScheme;
    }
    return config.apiUseTls ? httpsScheme : httpScheme;
  }

  Uri _buildBaseUrl([EndpointConfig? config]) {
    final resolvedConfig = config ?? endpointConfig;
    return Uri(
      scheme: _resolveAuthApiScheme(resolvedConfig),
      host: resolvedConfig.domain,
      port: resolvedConfig.apiPort,
    );
  }

  Uri _buildRegistrationUrl([EndpointConfig? config]) {
    const registerPath = '/register/new/';
    return _buildBaseUrl(config).replace(path: registerPath);
  }

  Uri _buildChangePasswordUrl() {
    const changePasswordPath = '/register/change_password/';
    return _buildBaseUrl().replace(path: changePasswordPath);
  }

  Uri _buildChangePasswordLegacyUrl() {
    const changePasswordLegacyPath = '/register/password/';
    return _buildBaseUrl().replace(path: changePasswordLegacyPath);
  }

  String? _registerErrorDetail(http.Response response) {
    final raw = response.body.trim();
    if (raw.isEmpty) {
      return null;
    }
    if (raw.contains('<') && raw.contains('>')) {
      return null;
    }
    final colonIndex = raw.indexOf(':');
    if (colonIndex != -1 && colonIndex + 1 < raw.length) {
      final suffix = raw.substring(colonIndex + 1).trim();
      if (suffix.isNotEmpty) {
        return suffix;
      }
    }
    return raw;
  }

  bool _detailMentionsAlreadyExists(String detail) {
    final normalized = detail.toLowerCase();
    final mentionsConflict =
        normalized.contains('already exists') ||
        normalized.contains('already registered') ||
        normalized.contains('account exists') ||
        normalized.contains('user exists');
    if (!mentionsConflict) {
      return false;
    }
    return normalized.contains('account') ||
        normalized.contains('user') ||
        normalized.contains('username') ||
        normalized.contains('jid');
  }

  bool _detailMentionsNotFound(String detail) {
    final normalized = detail.toLowerCase();
    final mentionsMissing =
        normalized.contains("doesn't exist") ||
        normalized.contains('does not exist') ||
        normalized.contains('not found') ||
        normalized.contains('no such account');
    if (!mentionsMissing) {
      return false;
    }
    return normalized.contains('account') ||
        normalized.contains('user') ||
        normalized.contains('username') ||
        normalized.contains('jid');
  }

  String? _userVisibleProvisioningErrorDetail(String? rawDetail) {
    final detail = rawDetail?.trim();
    if (detail == null || detail.isEmpty) {
      return null;
    }
    final normalized = detail.toLowerCase();
    if (normalized == 'signup rejected: empty localpart.' ||
        normalized == 'signup rejected: empty password.' ||
        normalized == 'signup request unauthorized.' ||
        normalized == 'signup request forbidden.' ||
        normalized == 'signup request rejected.' ||
        normalized == 'signup request failed: unexpected status.' ||
        normalized == 'change password rejected: authentication failed.' ||
        normalized == 'change password unavailable.' ||
        normalized == 'change password failed: invalid response.' ||
        normalized == 'account deletion rejected.') {
      return null;
    }
    return detail;
  }

  AuthMessage _signupFailureMessageForResponse(http.Response response) {
    final detail = _registerErrorDetail(response);
    if (response.statusCode == 409 ||
        (detail != null && _detailMentionsAlreadyExists(detail))) {
      return const AuthKeyMessage(AuthMessageKey.accountAlreadyExists);
    }
    if (detail != null) {
      return AuthRawMessage(detail);
    }
    return const AuthKeyMessage(AuthMessageKey.signupFailedTryAgain);
  }

  AuthMessage _signupFailureMessageForProvisioningError(
    provisioning.EmailProvisioningApiException error,
  ) {
    if (error
        is provisioning.EmailProvisioningApiInvalidConfigurationException) {
      return const AuthKeyMessage(AuthMessageKey.signupFailedTryAgain);
    }
    if (error is provisioning.EmailProvisioningApiAlreadyExistsException ||
        error.statusCode == 409) {
      return const AuthKeyMessage(AuthMessageKey.accountAlreadyExists);
    }
    final detail = _userVisibleProvisioningErrorDetail(error.debugMessage);
    if (detail != null && _detailMentionsAlreadyExists(detail)) {
      return const AuthKeyMessage(AuthMessageKey.accountAlreadyExists);
    }
    if (detail != null) {
      return AuthRawMessage(detail);
    }
    return const AuthKeyMessage(AuthMessageKey.signupFailedTryAgain);
  }

  AuthMessage _passwordChangeFailureMessageForResponse(http.Response response) {
    if (response.statusCode == 401 || response.statusCode == 403) {
      return const AuthKeyMessage(AuthMessageKey.passwordIncorrect);
    }
    final detail = _registerErrorDetail(response);
    if (detail != null && _detailMentionsNotFound(detail)) {
      return const AuthKeyMessage(AuthMessageKey.accountNotFound);
    }
    if (detail != null) {
      return AuthRawMessage(detail);
    }
    return const AuthKeyMessage(AuthMessageKey.passwordChangeFailed);
  }

  AuthMessage _hostedAccountFailureMessage(
    provisioning.EmailProvisioningApiException error, {
    required AuthMessageKey fallback,
  }) {
    if (_looksLikeConnectivityError(error)) {
      return const AuthKeyMessage(AuthMessageKey.connectionUnavailable);
    }
    if (error is provisioning.EmailProvisioningApiUnavailableException) {
      return const AuthKeyMessage(AuthMessageKey.emailServerUnreachable);
    }
    if (error is provisioning.EmailProvisioningApiRejectedException) {
      return switch (error.code) {
        provisioning.EmailProvisioningApiErrorCode.authFailed =>
          const AuthKeyMessage(AuthMessageKey.passwordIncorrect),
        provisioning.EmailProvisioningApiErrorCode.repairRequired =>
          const AuthKeyMessage(AuthMessageKey.accountRepairRequired),
        provisioning.EmailProvisioningApiErrorCode.idempotencyConflict =>
          const AuthKeyMessage(AuthMessageKey.idempotencyConflict),
        provisioning.EmailProvisioningApiErrorCode.rateLimited =>
          const AuthKeyMessage(AuthMessageKey.rateLimited),
        _ => _visibleHostedAccountDetail(error, fallback: fallback),
      };
    }
    if (error
        is provisioning.EmailProvisioningApiInvalidConfigurationException) {
      return AuthKeyMessage(fallback);
    }
    return _visibleHostedAccountDetail(error, fallback: fallback);
  }

  AuthMessage _visibleHostedAccountDetail(
    provisioning.EmailProvisioningApiException error, {
    required AuthMessageKey fallback,
  }) {
    final detail = _userVisibleProvisioningErrorDetail(error.debugMessage);
    if (detail != null) {
      return AuthRawMessage(detail);
    }
    return AuthKeyMessage(fallback);
  }

  AuthMessage _passwordChangeSuccessMessage(
    EmailPasswordRefreshResult refreshResult,
  ) => AuthKeyMessage(
    refreshResult.isConfirmed
        ? AuthMessageKey.passwordChangeSuccess
        : AuthMessageKey.passwordChangeReconnectPending,
  );

  Future<http.Response> _postRegisterForm({
    required Uri primary,
    required Map<String, String> body,
    Uri? fallback,
  }) async {
    final response = await _httpClient
        .post(primary, body: body)
        .timeout(_authRequestTimeout);
    if (fallback == null) {
      return response;
    }
    if (response.statusCode != 404) {
      return response;
    }

    final fallbackResponse = await _httpClient
        .post(fallback, body: body)
        .timeout(_authRequestTimeout);
    if (fallbackResponse.statusCode != 404) {
      return fallbackResponse;
    }
    final primaryDetail = _registerErrorDetail(response);
    final fallbackDetail = _registerErrorDetail(fallbackResponse);
    if (primaryDetail == null && fallbackDetail != null) {
      return fallbackResponse;
    }
    if (primaryDetail != null && fallbackDetail == null) {
      return response;
    }
    if (primaryDetail != null &&
        fallbackDetail != null &&
        fallbackDetail.length > primaryDetail.length) {
      return fallbackResponse;
    }
    return response;
  }

  void _emit(AuthenticationState state, {EndpointConfig? config}) {
    _updateLoginBackoff(state);
    var nextState = state.copyWithConfig(config ?? endpointConfig);
    final emailService = _emailService;
    if (nextState is AuthenticationComplete && emailService != null) {
      nextState = nextState.copyWithExternalEmailAccounts(
        ExternalEmailAccountManagementState(
          accounts: emailService.externalAccounts,
          externalSendingAvailable: emailService.externalEmailSendingAvailable,
          backfillingAddresses: emailService.existingHistoryImportAccounts,
        ),
      );
    }
    emit(nextState);
    if (!nextState.allowsAuthenticatedOperations) {
      _hostedAccountService?.deactivate();
    }
    if (nextState.allowsAuthenticatedOperations) {
      _syncXmppReconnectPauseTimer();
    } else {
      _cancelXmppReconnectPauseTimer();
    }
  }

  void _updateLoginBackoff(AuthenticationState nextState) {
    if (nextState.allowsAuthenticatedOperations) {
      _resetLoginBackoff();
      return;
    }
    if (state is AuthenticationLogInInProgress &&
        nextState is AuthenticationFailure) {
      if (nextState.message case AuthKeyMessage(
        key: AuthMessageKey.invalidCredentials ||
            AuthMessageKey.emailAuthFailed,
      )) {
        _recordLoginFailure();
      }
    }
  }

  void _recordLoginFailure() {
    const attemptIncrement = 1;
    _failedLoginAttempts += attemptIncrement;
    final delay = _loginBackoffDelay(_failedLoginAttempts);
    _loginBackoffUntil = DateTime.now().add(delay);
  }

  void _resetLoginBackoff() {
    _failedLoginAttempts = 0;
    _loginBackoffUntil = null;
  }

  Duration _loginBackoffDelay(int attempt) {
    const exponentOffset = 1;
    const multiplierBase = 2;
    const baseDelay = Duration(seconds: 2);
    const maxDelay = Duration(minutes: 2);
    final exponent = attempt - exponentOffset;
    final multiplier = math.pow(multiplierBase, exponent).round();
    final baseSeconds = baseDelay.inSeconds;
    final rawSeconds = baseSeconds * multiplier;
    final clampedSeconds = rawSeconds.clamp(
      baseDelay.inSeconds,
      maxDelay.inSeconds,
    );
    return Duration(seconds: clampedSeconds);
  }

  AuthMessage? _loginBackoffMessage() {
    final until = _loginBackoffUntil;
    if (until == null) {
      return null;
    }
    final remaining = until.difference(DateTime.now());
    if (remaining.isNegative) {
      _loginBackoffUntil = null;
      return null;
    }
    final seconds = remaining.inSeconds < 1 ? 1 : remaining.inSeconds;
    return AuthBackoffMessage(seconds);
  }

  Future<void> _recoverAuthTransaction() async {
    final txn = await _readAuthTransaction();
    if (txn == null) return;
    if (txn.committed) {
      await _clearAuthTransaction(expected: txn);
      return;
    }
    await _rollbackAuthTransaction(
      clearCredentials: txn.clearCredentialsOnFailure,
      jid: txn.jid,
      transaction: txn,
    );
  }

  Future<_AuthTransaction?> _readAuthTransaction() async {
    try {
      final raw = await _credentialStore.read(key: authTransactionStorageKey);
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return _AuthTransaction.fromJson(decoded);
    } on Exception catch (error, stackTrace) {
      _log.warning('Failed to read auth transaction', error, stackTrace);
      return null;
    }
  }

  Future<void> _persistAuthTransaction(_AuthTransaction txn) async {
    try {
      await _credentialStore.write(
        key: authTransactionStorageKey,
        value: jsonEncode(txn.toJson()),
      );
    } on Exception catch (error, stackTrace) {
      _log.warning('Failed to persist auth transaction', error, stackTrace);
    }
  }

  Future<void> _clearAuthTransaction({_AuthTransaction? expected}) async {
    if (expected != null) {
      final current = _authTransaction ?? await _readAuthTransaction();
      if (current != null && !current.hasSameIdentity(expected)) {
        return;
      }
      final stored = await _readAuthTransaction();
      if (stored != null && !stored.hasSameIdentity(expected)) {
        return;
      }
    }
    _authTransaction = null;
    try {
      await _credentialStore.delete(key: authTransactionStorageKey);
    } on Exception catch (error, stackTrace) {
      _log.warning('Failed to clear auth transaction', error, stackTrace);
    }
  }

  Future<bool> _authTransactionStillMatches(
    _AuthTransaction expected, {
    required bool allowMissing,
  }) async {
    final current = _authTransaction;
    if (current != null && !current.hasSameIdentity(expected)) {
      return false;
    }
    final stored = await _readAuthTransaction();
    if (stored == null) {
      return allowMissing;
    }
    return stored.hasSameIdentity(expected);
  }

  Future<bool> _clearStoredPassword() =>
      _clearCredentials([passwordStorageKey, passwordPreHashedStorageKey]);

  Future<bool> _clearCredentials(List<RegisteredCredentialKey> keys) async {
    var cleared = true;
    for (final key in keys) {
      if (!await _deleteAndConfirm(key)) cleared = false;
    }
    return cleared;
  }

  Future<bool> _clearStoredAutologinCredentials() async {
    final jidCleared = await _deleteAndConfirm(jidStorageKey);
    final passwordCleared = await _clearStoredPassword();
    return await _clearSkippedPasswordSecrets() &&
        passwordCleared &&
        jidCleared;
  }

  bool _hasPendingLogoutBarrier() => _logoutBarrierStore.isPending();

  Future<bool> _persistPendingLogoutBarrier() =>
      _logoutBarrierStore.writeAndConfirm();

  Future<void> _persistPendingLogoutBarrierBestEffort() async {
    try {
      if (!await _runLoggedLogoutStep(
        'persist logout barrier',
        _persistPendingLogoutBarrier,
      )) {
        _log.warning(
          'Logout barrier could not be confirmed; continuing logout.',
        );
      }
    } on FileSystemException catch (error, stackTrace) {
      _log.warning(
        'Logout barrier storage failed; continuing logout.',
        error,
        stackTrace,
      );
    }
  }

  Future<bool> _clearPendingLogoutBarrier() => _logoutBarrierStore.clear();

  Future<void> _suppressStoredAutologin() async {
    if (await _clearStoredAutologinCredentials()) {
      return;
    }
    if (!await _persistPendingLogoutBarrier()) {
      _log.warning('Failed to suppress stored login.');
    }
  }

  Future<T> _runLoggedLogoutStep<T>(
    String step,
    Future<T> Function() operation,
  ) async {
    final stopwatch = Stopwatch()..start();
    Logger('ProfileTrace').info('Logout step started: $step');
    try {
      return await operation();
    } finally {
      stopwatch.stop();
      Logger('ProfileTrace').info(
        'Logout step finished: $step '
        'elapsedMs=${stopwatch.elapsedMilliseconds}',
      );
    }
  }

  Future<bool> _clearXmppSessionTokensForLogout() async {
    try {
      await _runLoggedLogoutStep(
        'clear xmpp session tokens',
        _xmppService.clearSessionTokens,
      );
      return true;
    } on XmppException catch (error, stackTrace) {
      _log.warning('Failed to clear XMPP session tokens.', error, stackTrace);
      return false;
    }
  }

  Future<({bool durableCleanupSucceeded, bool runtimeOwnershipReleased})>
  _shutdownEmailForLogout({
    required String? jid,
    bool clearCredentials = true,
  }) async {
    try {
      final durableCleanupSucceeded = await _runLoggedLogoutStep(
        'email shutdown',
        () async =>
            await _availableEmailService?.shutdownForLogout(
              jid: jid,
              clearCredentials: clearCredentials,
            ) ??
            true,
      );
      return (
        durableCleanupSucceeded: durableCleanupSucceeded,
        runtimeOwnershipReleased: true,
      );
    } on EmailServiceException catch (error, stackTrace) {
      _log.warning(
        'Failed to shut down email during logout.',
        error,
        stackTrace,
      );
      return (durableCleanupSucceeded: false, runtimeOwnershipReleased: false);
    }
  }

  Future<bool> _clearAccountNotifications(String jid) =>
      _runAccountLocalCleanupStep('cancel account notifications', () async {
        await _cancelAccountNotifications
            ?.call(jid)
            .timeout(const Duration(seconds: 3));
      });

  Future<({bool durableCleanupSucceeded, bool runtimeOwnershipReleased})>
  _shutdownExplicitLogoutServices({
    required String? jid,
    bool deleting = false,
  }) async {
    final xmppTokenCleanupFuture = _clearXmppSessionTokensForLogout();
    final emailShutdownFuture = deleting || endpointConfig.smtpEnabled
        ? _shutdownEmailForLogout(jid: jid)
        : Future.value((
            durableCleanupSucceeded: true,
            runtimeOwnershipReleased: true,
          ));
    final shutdownResults = await Future.wait<Object>([
      xmppTokenCleanupFuture,
      emailShutdownFuture,
    ]);
    final xmppTokensCleared = shutdownResults[0] as bool;
    final emailShutdown =
        shutdownResults[1]
            as ({bool durableCleanupSucceeded, bool runtimeOwnershipReleased});
    return (
      durableCleanupSucceeded:
          xmppTokensCleared && emailShutdown.durableCleanupSucceeded,
      runtimeOwnershipReleased: emailShutdown.runtimeOwnershipReleased,
    );
  }

  Future<bool> _clearSkippedPasswordSecrets() {
    _passwordWasSkipped = false;
    return _clearCredentials([
      passwordSkippedStorageKey,
      skippedPasswordRawStorageKey,
    ]);
  }

  Future<bool> loadPasswordWasSkippedChoice() async {
    if (!_credentialStorageAvailable) {
      _passwordWasSkipped = false;
      return false;
    }
    final stored = await _credentialStore.read(key: passwordSkippedStorageKey);
    final parsed = _parseBool(stored);
    final resolved = parsed ?? false;
    _passwordWasSkipped = resolved;
    return resolved;
  }

  Future<void> _restorePasswordSkippedMode() async {
    final previous = _passwordWasSkipped;
    final wasSkipped = await loadPasswordWasSkippedChoice();
    if (state.allowsAuthenticatedOperations && previous != wasSkipped) {
      emit(state.copyWithConfig(endpointConfig));
    }
  }

  Future<String?> currentEmailPasswordForAccount(String accountJid) async {
    final normalized = validatedAccountAddress(accountJid);
    if (normalized == null) return null;
    return _resolveDeviceOnlyPassword(jid: normalized);
  }

  Future<String?> _resolveDeviceOnlyPassword({required String jid}) async {
    if (!sameNormalizedAddressValue(_xmppService.myJid, jid)) return null;
    if (passwordWasSkipped && !_hasPendingLogoutBarrier()) {
      final owner = await _credentialStore.read(key: jidStorageKey);
      if (sameNormalizedAddressValue(owner, jid)) {
        final raw = await _credentialStore.read(
          key: skippedPasswordRawStorageKey,
        );
        if (raw != null && raw.isNotEmpty) return raw;
      }
    }
    final emailService = _emailService;
    if (emailService == null) {
      return null;
    }
    try {
      final account = await emailService.currentAccount(jid);
      if (account == null ||
          !sameNormalizedAddressValue(account.address, jid)) {
        return null;
      }
      return account.password.isEmpty ? null : account.password;
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Failed to resolve device-only password from email account',
        error,
        stackTrace,
      );
      return null;
    }
  }

  Future<bool> _deleteAndConfirm(RegisteredCredentialKey key) async =>
      await _credentialStore.delete(key: key) &&
      await _credentialStore.readResult(key: key) is CredentialReadAbsent;

  RegisteredCredentialKey _databaseCleanupKey(String jid) =>
      CredentialStore.registerKey('database_cleanup_v1_${_normalizeJid(jid)}');

  List<Object?>? _cleanupRecord(String record) {
    try {
      final value = jsonDecode(record);
      if (value is List && (value.length == 2 || value.length == 3)) {
        return value;
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  Future<bool> _finishLocalCleanup(String jid, String record) async {
    final decoded = _cleanupRecord(record);
    if (decoded == null) return false;
    final owner = decoded.first;
    final prefix = decoded[1];
    if (owner is! String ||
        prefix is! String ||
        validatedAccountAddress(owner) != owner ||
        !sameNormalizedAddressValue(owner, jid) ||
        tryNormalizeAppOwnedPathSegment(prefix) != prefix) {
      return false;
    }
    final mappings = {
      databasePrefixCredentialKey(owner),
      databasePrefixCredentialKey(_normalizeJid(owner)),
      databasePrefixCredentialKey(jid),
    };
    for (final key in mappings) {
      final mapping = await _credentialStore.readResult(key: key);
      if (mapping is CredentialReadFailure ||
          mapping is CredentialReadValue && mapping.value != prefix) {
        return false;
      }
    }
    if (decoded.length == 3) {
      final accounts = decoded.last;
      if (accounts is! List) return false;
      for (final account in accounts) {
        if (account is! String ||
            validatedBareAddress(account) != account ||
            !await _deleteAndConfirm(
              linkedXmppPasswordCredentialKey(
                principalJid: owner,
                accountJid: account,
              ),
            )) {
          return false;
        }
      }
      final secret = await _credentialStore.readResult(
        key: databasePassphraseCredentialKey(prefix),
      );
      if (secret is CredentialReadFailure) return false;
      final passphrase = secret is CredentialReadValue ? secret.value : null;
      final mail = _availableEmailService;
      if (!await _clearAccountNotifications(owner)) return false;
      if (isAxiJid(owner)) await _hostedAccountService?.forget(owner);
      if (mail != null) {
        if (!await mail.clearStoredCredentials(jid: owner)) return false;
        await mail.cleanupUnregisterLocalData(
          databasePrefix: prefix,
          databasePassphrase: passphrase,
        );
      } else if (await EmailService.hasStoredMailbox(
        _credentialStore,
        owner,
        prefix,
      )) {
        return false;
      }
      await _xmppService.cleanupUnregisterLocalData(
        jid: owner,
        databasePrefix: prefix,
      );
      await _accountLocalDataCleanup?.call(
        accountJid: owner,
        databasePrefix: prefix,
        databasePassphrase: passphrase,
      );
      final saved = await _credentialStore.readResult(key: jidStorageKey);
      if (saved is CredentialReadFailure ||
          (saved is CredentialReadAbsent ||
                  saved is CredentialReadValue &&
                      sameNormalizedAddressValue(saved.value, owner)) &&
              !await _clearStoredAutologinCredentials()) {
        return false;
      }
      if (!await _storeAndConfirm(
        _databaseCleanupKey(owner),
        jsonEncode([owner, prefix]),
      )) {
        return false;
      }
    }
    for (final key in {...mappings, databasePassphraseCredentialKey(prefix)}) {
      if (!await _deleteAndConfirm(key)) return false;
    }
    return await _clearPartialUnregisterJidIfMatches(owner) &&
        await _deleteAndConfirm(_databaseCleanupKey(owner));
  }

  Future<void> _clearStoredSmtpCredentials(
    String jid, {
    bool preserveActiveSession = false,
  }) async {
    if (!endpointConfig.smtpEnabled) {
      return;
    }
    await _emailService?.clearStoredCredentials(
      jid: jid,
      preserveActiveSession: preserveActiveSession,
    );
  }

  Future<void> persistRememberMeChoice(bool rememberMe) async {
    await _credentialStore.write(
      key: rememberMeChoiceKey,
      value: rememberMe.toString(),
    );
  }

  Future<bool> loadRememberMeChoice() async {
    if (!_credentialStorageAvailable) return false;
    return switch (await _credentialStore.readResult(
      key: rememberMeChoiceKey,
    )) {
      CredentialReadAbsent() => true,
      CredentialReadValue(:final value) => _parseBool(value) == true,
      CredentialReadFailure() => false,
    };
  }

  Future<bool> _hasPartialUnregisterJid(String jid) async {
    final stored = await _credentialStore.read(key: partialUnregisterJidKey);
    return normalizedAddressValue(validatedAccountAddress(stored)) ==
        _normalizeJid(jid);
  }

  Future<String?> _readPartialUnregisterDatabasePrefix(String jid) async {
    if (!await _hasPartialUnregisterJid(jid)) {
      return null;
    }
    final stored = await _credentialStore.read(
      key: partialUnregisterDatabasePrefixKey,
    );
    return _validatedDatabasePrefix(
      stored,
      logContext: 'reading pending unregister cleanup prefix',
    );
  }

  Future<bool> _clearPartialUnregisterJidIfMatches(String jid) async {
    final key = _deletionKey(jid);
    final saved = await _credentialStore.readResult(key: key);
    if (saved is CredentialReadFailure) return false;
    if (saved is CredentialReadValue) {
      if (_cleanupRecord(saved.value) case [
        _,
        _,
        final String token,
      ] when token != 'xmpp' && _logoutBarrierStore.deletionConfirmed(token)) {
        await _logoutBarrierStore.forgetDeletion(token);
      }
    }
    if (!await _deleteAndConfirm(key)) return false;
    if (!await _hasPartialUnregisterJid(jid)) return true;
    return await _deleteAndConfirm(partialUnregisterDatabasePrefixKey) &&
        await _deleteAndConfirm(partialUnregisterJidKey);
  }

  Future<_StoredLoginCredentials> _readStoredLoginCredentials() async {
    Future<String?> read(RegisteredCredentialKey key) async =>
        switch (await _credentialStore.readResult(key: key)) {
          CredentialReadValue(:final value) => value,
          CredentialReadAbsent() => null,
          CredentialReadFailure(:final error) => throw error,
        };
    return _StoredLoginCredentials(
      jid: await read(jidStorageKey),
      password: await read(passwordStorageKey),
      passwordPreHashed: _parseBool(await read(passwordPreHashedStorageKey)),
    );
  }

  Future<void> _handleLifecycleResume(
    String source, {
    _EmailReconnectRecovery emailRecovery = _EmailReconnectRecovery.normal,
  }) async {
    _cancelXmppReconnectPauseTimer();
    final activeLifecycleResume = _activeLifecycleResume;
    if (activeLifecycleResume != null) {
      _log.info(
        'Joining active lifecycle resume: source=$source '
        'state=${state.runtimeType}',
      );
      if (emailRecovery == _EmailReconnectRecovery.foregroundResume) {
        unawaited(
          _triggerEmailReconnect(
            waitForNetworkAvailable: false,
            recovery: emailRecovery,
          ),
        );
      }
      await activeLifecycleResume;
      return;
    }

    final lifecycleResume = _runLifecycleResume(
      source: source,
      emailRecovery: emailRecovery,
    );
    _activeLifecycleResume = lifecycleResume;
    try {
      await lifecycleResume;
    } finally {
      if (identical(_activeLifecycleResume, lifecycleResume)) {
        _activeLifecycleResume = null;
      }
    }
  }

  AppLifecycleState? get _effectiveLifecycleState =>
      WidgetsBinding.instance.lifecycleState ?? _latestLifecycleState;

  bool _isXmppReconnectPauseBackground(AppLifecycleState? state) =>
      state != null &&
      state != AppLifecycleState.resumed &&
      state != AppLifecycleState.inactive;

  bool get _isDesktopLifecyclePlatform {
    return switch (defaultTargetPlatform) {
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows => true,
      TargetPlatform.android ||
      TargetPlatform.fuchsia ||
      TargetPlatform.iOS => false,
    };
  }

  bool _linkedXmppSessionsShouldRun(AppLifecycleState? lifecycleState) =>
      state.allowsAuthenticatedOperations &&
      (_isDesktopLifecyclePlatform ||
          foregroundServiceActive.value ||
          !_isXmppReconnectPauseBackground(lifecycleState) ||
          _xmppReconnectPauseTimer?.isActive == true);

  void _syncXmppReconnectPauseTimer() {
    if (!state.allowsAuthenticatedOperations ||
        !endpointConfig.xmppEnabled ||
        _isDesktopLifecyclePlatform ||
        !_isXmppReconnectPauseBackground(_effectiveLifecycleState) ||
        foregroundServiceActive.value) {
      _cancelXmppReconnectPauseTimer();
      return;
    }
    if (_xmppReconnectPauseTimer != null) {
      return;
    }
    _xmppReconnectPauseTimer = Timer(
      _xmppReconnectPauseDelay,
      _handleXmppReconnectPauseTimer,
    );
  }

  void _cancelXmppReconnectPauseTimer() {
    _xmppReconnectPauseTimer?.cancel();
    _xmppReconnectPauseTimer = null;
  }

  Future<void> _handleXmppReconnectPauseTimer() async {
    try {
      await _pauseXmppAutomaticReconnectIfStillBackgrounded();
    } on Exception catch (error, stackTrace) {
      _log.fine(
        'Failed to pause background XMPP automatic reconnect.',
        error,
        stackTrace,
      );
    }
  }

  Future<void> _pauseXmppAutomaticReconnectIfStillBackgrounded() async {
    if (!state.allowsAuthenticatedOperations) {
      return;
    }
    if (!endpointConfig.xmppEnabled) {
      return;
    }
    if (!_isXmppReconnectPauseBackground(_effectiveLifecycleState)) {
      return;
    }
    if (foregroundServiceActive.value) {
      return;
    }
    try {
      await _xmppService.pauseAutomaticReconnect();
    } finally {
      await _linkedXmppAccountService?.setForeground(
        _linkedXmppSessionsShouldRun(_effectiveLifecycleState),
      );
    }
  }

  Future<void> _runLifecycleResume({
    required String source,
    required _EmailReconnectRecovery emailRecovery,
  }) async {
    _log.info(
      'Handling lifecycle resume: source=$source '
      'state=${state.runtimeType} '
      'xmppConnected=${_xmppService.connected} '
      'xmppHasSettings=${_xmppService.hasConnectionSettings} '
      'foregroundActive=${foregroundServiceActive.value}',
    );
    if (!state.allowsAuthenticatedOperations) {
      return;
    }
    await _resumeStickySession(source: source, emailRecovery: emailRecovery);
  }

  Future<void> _handleLifecycleDetach() async {
    if (_preserveSessionOnDetach) return;
    if (state.allowsAuthenticatedOperations &&
        _hasNotificationPermissionDetachAllowance()) {
      _log.info('Preserving active session during lifecycle detach handoff.');
      return;
    }
    if (_isDesktopLifecyclePlatform) {
      _log.info('Preserving active session during desktop lifecycle detach.');
      return;
    }
    await _endSessionForShutdown();
  }

  static const Duration _notificationPermissionDetachAllowanceDuration =
      Duration(minutes: 5);

  bool _hasNotificationPermissionDetachAllowance() {
    final expiresAt = _notificationPermissionDetachAllowanceExpiresAt;
    if (expiresAt == null) {
      return false;
    }
    if (!DateTime.now().isBefore(expiresAt)) {
      endNotificationPermissionDetachAllowance();
      return false;
    }
    return true;
  }

  Future<void> prepareForAppExit() async {
    if (state is AuthenticationExplicitLogoutInProgress ||
        state is AuthenticationSessionEnding) {
      await stream.firstWhere(
        (state) =>
            state is! AuthenticationExplicitLogoutInProgress &&
            state is! AuthenticationSessionEnding,
      );
      return;
    }
    await _endSessionForShutdown();
  }

  Future<void> _endSessionForShutdown() async {
    if (!state.allowsAuthenticatedOperations ||
        _shouldPreserveBackgroundSession()) {
      return;
    }
    await _endAuthenticationSession(
      reason: _AuthenticationSessionEndReason.lifecycleShutdown,
      expectedJid: _xmppService.myJid,
    );
  }

  bool _shouldPreserveBackgroundSession() {
    if (!withForeground || !foregroundServiceActive.value) {
      return false;
    }
    if (endpointConfig.xmppEnabled && _xmppService.hasConnectionSettings) {
      return true;
    }
    if (endpointConfig.smtpEnabled) {
      return _emailService?.hasInMemoryReconnectContext ?? false;
    }
    return false;
  }

  Future<void> _resumeStickySession({
    required String source,
    required _EmailReconnectRecovery emailRecovery,
  }) async {
    _log.info(
      'Resuming sticky session: source=$source '
      'xmppConnected=${_xmppService.connected} '
      'xmppHasSettings=${_xmppService.hasConnectionSettings}',
    );
    final readBackgroundPreference = _readStickyReconnectBackgroundPreference;
    if (readBackgroundPreference != null) {
      final backgroundMessagingEnabled = await readBackgroundPreference();
      if (!state.allowsAuthenticatedOperations) {
        return;
      }
      await _foregroundRuntimeController?.restoreIfPreferred(
        desired: backgroundMessagingEnabled,
      );
    }
    if (!state.allowsAuthenticatedOperations) {
      return;
    }
    unawaited(
      _triggerEmailReconnect(
        waitForNetworkAvailable: false,
        recovery: emailRecovery,
      ),
    );
    if (!state.allowsAuthenticatedOperations) {
      return;
    }
    await _reconnectXmppForStickySession(source: source);
  }

  bool _hasEmailReconnectContext(EndpointConfig config) =>
      !config.smtpEnabled ||
      (_emailService?.hasInMemoryReconnectContext ?? false);

  Future<void> _reconnectXmppForStickySession({required String source}) async {
    if (!state.allowsAuthenticatedOperations || !endpointConfig.xmppEnabled) {
      _log.fine(
        'Skipping sticky-session XMPP reconnect: source=$source xmppDisabled=true',
      );
      return;
    }

    try {
      _log.info(
        'Requesting lifecycle-resume XMPP reconnect. '
        'source=$source',
      );
      await _xmppService.requestReconnect(ReconnectTrigger.resume);
    } on Exception {
      // Ignore: network failures are non-fatal for sticky sessions.
    }
  }

  Future<void> _triggerEmailReconnect({
    bool waitForNetworkAvailable = true,
    _EmailReconnectRecovery recovery = _EmailReconnectRecovery.normal,
    bool allowAutoLogout = true,
  }) async {
    final emailReconnectGeneration = _emailReconnectGeneration;
    await _resumeEmailReconnectIfPossible(
      jid: _xmppService.myJid,
      requireStoredCredentials: state is! AuthenticationLogInInProgress,
      waitForNetworkAvailable: waitForNetworkAvailable,
      recovery: recovery,
      allowAutoLogout: allowAutoLogout,
      emailReconnectGeneration: emailReconnectGeneration,
    );
  }

  Future<void> _resumeEmailReconnectIfPossible({
    required String? jid,
    required bool requireStoredCredentials,
    required int emailReconnectGeneration,
    bool waitForNetworkAvailable = true,
    _EmailReconnectRecovery recovery = _EmailReconnectRecovery.normal,
    bool allowAutoLogout = true,
  }) async {
    if (state is! AuthenticationLogInInProgress &&
        !state.allowsAuthenticatedOperations) {
      return;
    }
    if (!_emailReconnectGenerationIsCurrent(emailReconnectGeneration)) {
      return;
    }
    final config = endpointConfig;
    if (!config.smtpEnabled) {
      return;
    }
    final emailService = _emailService;
    if (emailService == null) {
      return;
    }
    if (jid == null) {
      return;
    }
    if (await _emailRecoveryBlocked(jid) ||
        !_emailReconnectGenerationIsCurrent(emailReconnectGeneration)) {
      return;
    }
    if (_deferredEmailProvisioningCompleter != null) {
      return;
    }
    final isReady = emailService.syncState.status == EmailSyncStatus.ready;
    if (isReady && emailService.hasActiveSession) {
      if (recovery == _EmailReconnectRecovery.foregroundResume) {
        if (waitForNetworkAvailable) {
          await _notifyEmailNetworkAvailable(
            emailService,
            recovery: recovery,
            emailReconnectGeneration: emailReconnectGeneration,
          );
        } else {
          unawaited(
            _notifyEmailNetworkAvailable(
              emailService,
              recovery: recovery,
              emailReconnectGeneration: emailReconnectGeneration,
            ),
          );
        }
      }
      return;
    }
    if (requireStoredCredentials) {
      final hasCredentials = await _hasEmailReconnectCredentials(jid);
      if (!_emailReconnectGenerationIsCurrent(emailReconnectGeneration) ||
          !state.allowsAuthenticatedOperations) {
        return;
      }
      if (!hasCredentials) {
        _log.fine('Email recovery awaits credentials for its owning account.');
        return;
      }
    }
    try {
      await _attemptEmailProvisioningRecovery(
        jid: jid,
        allowAutoLogout: allowAutoLogout,
        emailReconnectGeneration: emailReconnectGeneration,
      );
      if (!_emailReconnectGenerationIsCurrent(emailReconnectGeneration) ||
          !state.allowsAuthenticatedOperations) {
        return;
      }
      if (!await emailService.canReconnectConfiguredSession(jid: jid)) {
        return;
      }
      if (!_emailReconnectGenerationIsCurrent(emailReconnectGeneration) ||
          !state.allowsAuthenticatedOperations) {
        return;
      }
      if (waitForNetworkAvailable) {
        await _notifyEmailNetworkAvailable(
          emailService,
          recovery: recovery,
          emailReconnectGeneration: emailReconnectGeneration,
        );
      } else {
        unawaited(
          _notifyEmailNetworkAvailable(
            emailService,
            recovery: recovery,
            emailReconnectGeneration: emailReconnectGeneration,
          ),
        );
      }
    } on Exception catch (error, stackTrace) {
      _log.finer('Email reconnect trigger failed', error, stackTrace);
    }
  }

  Future<void> _notifyEmailNetworkAvailable(
    EmailService emailService, {
    required _EmailReconnectRecovery recovery,
    required int emailReconnectGeneration,
  }) async {
    try {
      if (!_emailReconnectGenerationIsCurrent(emailReconnectGeneration) ||
          !state.allowsAuthenticatedOperations) {
        return;
      }
      switch (recovery) {
        case _EmailReconnectRecovery.normal:
          await emailService.handleNetworkAvailable();
        case _EmailReconnectRecovery.foregroundResume:
          await emailService.handleForegroundResumeNetworkAvailable();
      }
    } on Exception catch (error, stackTrace) {
      _log.finer('Email reconnect trigger failed', error, stackTrace);
    }
  }

  Future<String?> _connectXmppForAuthentication({
    required _AuthenticationAttempt attempt,
    required String jid,
    required String password,
    required String databasePrefix,
    required String databasePassphrase,
    required bool passwordPreHashed,
  }) async {
    try {
      return await _awaitOwnedAuthentication(attempt, () async {
        await _beforeXmppConnect?.call(jid);
        attempt.throwIfCancelled();
        return _xmppService.connect(
          jid: jid,
          password: password,
          databasePrefix: databasePrefix,
          databasePassphrase: databasePassphrase,
          preHashed: passwordPreHashed,
          reuseExistingSession: false,
          forceFreshAuthentication: true,
        );
      });
    } on TimeoutException catch (error) {
      throw XmppNetworkException(error);
    }
  }

  Future<void> _cancelOwnedAuthentication(
    _AuthenticationAttempt attempt,
  ) async {
    if (!attempt.ownsPrincipalSession) return;
    final pending = attempt.nativeCleanup;
    if (pending != null) return pending;
    final principal = attempt.principalJid;
    if (principal == null) {
      throw StateError('Authentication cleanup requires its principal.');
    }
    final currentPrincipal = _xmppService.myJid;
    if (currentPrincipal != null &&
        !sameNormalizedAddressValue(currentPrincipal, principal)) {
      throw StateError('Authentication cleanup cannot stop another principal.');
    }
    final cleanup = () async {
      _invalidateEmailReconnectGeneration();
      var released = true;
      Future<void> disconnectXmpp() async {
        try {
          await _xmppService.disconnect();
        } on XmppException catch (error, stackTrace) {
          released = false;
          _log.warning(
            'Authentication XMPP cancellation failed.',
            error,
            stackTrace,
          );
        }
      }

      Future<void> stopEmail() async {
        if (!endpointConfig.smtpEnabled) return;
        final result = await _shutdownEmailForLogout(
          jid: principal,
          clearCredentials: false,
        );
        if (!result.runtimeOwnershipReleased) released = false;
      }

      try {
        await Future.wait<void>([
          disconnectXmpp(),
          stopEmail(),
        ]).timeout(_logoutCleanupTimeout);
      } on TimeoutException {
        released = false;
      }
      if (!released) {
        _terminateProcess();
        throw const BackgroundRestoreCancelled();
      }
    }();
    attempt.nativeCleanup = cleanup;
    await cleanup;
  }

  Future<T> _awaitOwnedAuthentication<T>(
    _AuthenticationAttempt attempt,
    Future<T> Function() start,
  ) async {
    attempt.throwIfCancelled();
    Future<T>? operation;
    Future<void> settle() async {
      final pending = operation;
      if (pending == null) return;
      try {
        await pending;
      } on Exception catch (error, stackTrace) {
        _log.fine(
          'Authentication work settled after cancellation.',
          error,
          stackTrace,
        );
      }
    }

    Future<void> cancelAndSettle() async {
      final cleanup = () async {
        await _cancelOwnedAuthentication(attempt);
        await settle();
      }();
      await cleanup.timeout(
        _logoutCleanupTimeout,
        onTimeout: () {
          _terminateProcess();
          throw const BackgroundRestoreCancelled();
        },
      );
    }

    try {
      final remaining = attempt.remaining(_authRequestTimeout);
      final pending = start();
      operation = pending;
      final result = await Future.any<T>([
        pending,
        attempt.cancelled.future.then<T>(
          (_) => throw const BackgroundRestoreCancelled(),
        ),
      ]).timeout(remaining);
      attempt.throwIfCancelled();
      return result;
    } on TimeoutException {
      attempt.cancel();
      await cancelAndSettle();
      rethrow;
    } on BackgroundRestoreCancelled {
      await cancelAndSettle();
      rethrow;
    }
  }

  Future<void> _attemptEmailProvisioningRecovery({
    required String jid,
    required bool allowAutoLogout,
    required int emailReconnectGeneration,
  }) async {
    if (!state.allowsAuthenticatedOperations) {
      return;
    }
    await _emailProvisioningRecoveryQueue.run(() async {
      if (!_emailReconnectGenerationIsCurrent(emailReconnectGeneration) ||
          !state.allowsAuthenticatedOperations ||
          !sameNormalizedAddressValue(_xmppService.myJid, jid)) {
        return;
      }
      const cooldown = Duration(seconds: 30);
      final now = DateTime.timestamp();
      final lastAttempt = _lastEmailProvisioningRecoveryAt;
      if (lastAttempt != null && now.difference(lastAttempt) < cooldown) {
        return;
      }
      _lastEmailProvisioningRecoveryAt = now;
      await _attemptEmailProvisioningRecoveryInternal(
        jid: jid,
        allowAutoLogout: allowAutoLogout,
        emailReconnectGeneration: emailReconnectGeneration,
      );
    });
  }

  Future<void> _attemptEmailProvisioningRecoveryInternal({
    required String jid,
    required bool allowAutoLogout,
    required int emailReconnectGeneration,
  }) async {
    if (!_emailReconnectGenerationIsCurrent(emailReconnectGeneration)) {
      return;
    }
    if (!endpointConfig.smtpEnabled) {
      return;
    }
    final emailService = _emailService;
    if (emailService == null) {
      return;
    }
    if (!state.allowsAuthenticatedOperations) {
      return;
    }
    final lastError = _lastEmailProvisioningError;
    final syncState = emailService.syncState;
    if (await emailService.canReconnectConfiguredSession(jid: jid)) return;
    if (!(lastError?.isRecoverable ?? false) &&
        !(lastError == null && syncState.requiresAttention) &&
        emailService.hasActiveSession) {
      return;
    }
    final secrets = await _readDatabaseSecrets(jid);
    if (!_emailReconnectGenerationIsCurrent(emailReconnectGeneration)) {
      return;
    }
    if (!secrets.hasSecrets) {
      return;
    }
    EmailAccount? account;
    try {
      account = await emailService.currentAccount(jid);
    } on Exception catch (error, stackTrace) {
      const logMessage = 'Failed to read email credentials for retry';
      _log.finer(logMessage, error, stackTrace);
      return;
    }
    if (!_emailReconnectGenerationIsCurrent(emailReconnectGeneration)) {
      return;
    }
    if (account != null && !sameNormalizedAddressValue(account.address, jid)) {
      return;
    }
    final sessionCredentials = emailService.sessionCredentials;
    final sessionPassword =
        sessionCredentials != null &&
            sameNormalizedAddressValue(sessionCredentials.address, jid)
        ? _nonEmptyPassword(sessionCredentials.password)
        : null;
    final password = _nonEmptyPassword(account?.password) ?? sessionPassword;
    if (!state.allowsAuthenticatedOperations) return;
    await _ensureEmailProvisioned(
      databasePrefix: secrets.prefix!,
      databasePassphrase: secrets.passphrase!,
      jid: jid,
      enforceProvisioning: false,
      allowOfflineOnRecoverable: true,
      mode: _EmailProvisioningMode.deferred,
      emailPassword: password,
      persistCredentials:
          _currentSavedLoginAvailability == SavedLoginAvailability.available,
      retryUnfinishedSetup: true,
      allowAutoLogout: allowAutoLogout,
      emailReconnectGeneration: emailReconnectGeneration,
    );
  }

  Future<void> _handleForegroundServiceActiveChanged() async {
    _syncXmppReconnectPauseTimer();
    await _linkedXmppAccountService?.setForeground(
      _linkedXmppSessionsShouldRun(_effectiveLifecycleState),
    );
  }

  Future<_DatabaseSecrets> _readDatabaseSecrets(
    String jid, {
    bool failOnReadError = false,
    String? savedJid,
  }) async {
    Future<String?> readSecret(RegisteredCredentialKey key) async {
      if (!failOnReadError) {
        return _credentialStore.read(key: key);
      }
      return switch (await _credentialStore.readResult(key: key)) {
        CredentialReadValue(:final value) => value,
        CredentialReadAbsent() => null,
        CredentialReadFailure(:final error) => throw error,
      };
    }

    final prefixKey = databasePrefixCredentialKey(_normalizeJid(jid));
    final canonical = await readSecret(prefixKey);
    var storedPrefix = canonical;
    for (final spelling in {
      jid,
      if (savedJid != null &&
          validatedAccountAddress(savedJid) == savedJid &&
          sameNormalizedAddressValue(savedJid, jid))
        savedJid,
    }) {
      final key = databasePrefixCredentialKey(spelling);
      if (key == prefixKey) continue;
      final value = await readSecret(key);
      if (value == null) continue;
      if (storedPrefix != null && storedPrefix != value) {
        if (!failOnReadError) return const _DatabaseSecrets();
        throw const FormatException('Conflicting account database prefixes.');
      }
      storedPrefix = value;
    }
    final prefix = _validatedDatabasePrefix(
      storedPrefix,
      logContext: 'reading stored database secrets',
    );
    if (failOnReadError && storedPrefix != null && prefix == null) {
      throw const FormatException('Invalid account database prefix.');
    }
    return _DatabaseSecrets(
      prefix: prefix,
      passphrase: prefix == null
          ? null
          : await readSecret(databasePassphraseCredentialKey(prefix)),
      needsCanonicalPrefix: canonical == null,
    );
  }

  Future<bool> _hasEmailReconnectCredentials(String jid) async {
    final emailService = _emailService;
    if (emailService == null) {
      return false;
    }
    if (emailService.hasInMemoryReconnectContext ||
        emailService.hasActiveSession) {
      return true;
    }
    final secrets = await _readDatabaseSecrets(jid);
    if (!secrets.hasSecrets) {
      return false;
    }
    final storedAccount = await emailService.currentAccount(jid);
    final storedPassword = _nonEmptyPassword(storedAccount?.password);
    final storedAddress = _normalizedCredentialAddress(storedAccount?.address);
    final sessionCredentials = emailService.sessionCredentials;
    String? sessionPassword;
    String? sessionAddress;
    if (sessionCredentials != null &&
        sameNormalizedAddressValue(sessionCredentials.address, jid)) {
      sessionPassword = _nonEmptyPassword(sessionCredentials.password);
      sessionAddress = _normalizedCredentialAddress(sessionCredentials.address);
    }
    final hasStoredCredentials =
        storedPassword != null && storedAddress != null;
    final hasSessionCredentials =
        sessionPassword != null && sessionAddress != null;
    return hasStoredCredentials || hasSessionCredentials;
  }

  String? _nonEmptyPassword(String? password) =>
      password == null || password.isEmpty ? null : password;

  String? _normalizedCredentialAddress(String? address) {
    final normalized = address?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }

  Future<void> _updateAuthTransactionCredentialClearance(
    bool shouldClear,
  ) async {
    final txn = _authTransaction ?? await _readAuthTransaction();
    if (txn == null || txn.clearCredentialsOnFailure == shouldClear) {
      return;
    }
    final updated = txn.copyWith(clearCredentialsOnFailure: shouldClear);
    _authTransaction = updated;
    await _persistAuthTransaction(updated);
  }

  bool? _parseBool(String? raw) {
    if (raw == null) {
      return null;
    }
    final normalized = raw.toLowerCase().trim();
    if (normalized == 'true') {
      return true;
    }
    if (normalized == 'false') {
      return false;
    }
    return null;
  }

  Future<void> _startAuthTransaction({
    required String jid,
    required bool clearCredentialsOnFailure,
  }) async {
    _invalidateEmailReconnectGeneration();
    final txn = _AuthTransaction(
      id: const Uuid().v4(),
      jid: jid,
      clearCredentialsOnFailure: clearCredentialsOnFailure,
    );
    _authTransaction = txn;
    await _persistAuthTransaction(txn);
  }

  Future<void> _markXmppConnected() async {
    final txn = _authTransaction;
    if (txn == null || txn.xmppConnected) {
      return;
    }
    final updated = txn.copyWith(xmppConnected: true);
    _authTransaction = updated;
    await _persistAuthTransaction(updated);
  }

  Future<void> _markSmtpProvisioned() async {
    final txn = _authTransaction;
    if (txn == null || txn.smtpProvisioned) {
      return;
    }
    final updated = txn.copyWith(smtpProvisioned: true);
    _authTransaction = updated;
    await _persistAuthTransaction(updated);
  }

  Future<void> _completeAuthTransaction() async {
    final txn = _authTransaction;
    if (txn == null) {
      return;
    }
    final committed = txn.copyWith(committed: true);
    _authTransaction = committed;
    await _persistAuthTransaction(committed);
    await _clearAuthTransaction(expected: committed);
  }

  Future<void> _suppressStoredLoginFor(String jid) async {
    switch (await _credentialStore.readResult(key: jidStorageKey)) {
      case CredentialReadValue(:final value):
        if (sameNormalizedAddressValue(value, jid)) {
          await _suppressStoredAutologin();
        }
      case CredentialReadFailure():
        await _persistPendingLogoutBarrierBestEffort();
      case CredentialReadAbsent():
        break;
    }
  }

  Future<void> _rollbackAuthTransaction({
    required bool clearCredentials,
    required String jid,
    _AuthTransaction? transaction,
  }) async {
    final txn = transaction ?? _authTransaction ?? await _readAuthTransaction();
    if (txn == null) {
      if (clearCredentials) {
        await _suppressStoredLoginFor(jid);
        await _clearStoredSmtpCredentials(jid);
      }
      return;
    }
    if (transaction == null) {
      _authTransaction = txn;
    } else if (!await _authTransactionStillMatches(txn, allowMissing: false)) {
      return;
    }
    final shouldClearCredentials =
        clearCredentials || txn.clearCredentialsOnFailure;
    if (shouldClearCredentials || txn.smtpProvisioned) {
      await _cancelPendingEmailProvisioning(
        txn.jid,
        clearCredentials: shouldClearCredentials,
      );
      if (!await _authTransactionStillMatches(
        txn,
        allowMissing: transaction == null,
      )) {
        return;
      }
    }
    if (txn.xmppConnected || _xmppService.connected) {
      await _xmppService.disconnect();
      if (!await _authTransactionStillMatches(
        txn,
        allowMissing: transaction == null,
      )) {
        return;
      }
    }
    if (shouldClearCredentials) {
      await _suppressStoredLoginFor(txn.jid);
    }
    await _clearAuthTransaction(expected: txn);
  }

  @override
  Future<void> close() async {
    _hostedAccountService?.deactivate();
    _activeAuthenticationAttempt?.cancel();
    _invalidateEmailReconnectGeneration();
    endNotificationPermissionDetachAllowance();
    _cancelXmppReconnectPauseTimer();
    if (state is AuthenticationExplicitLogoutInProgress ||
        state is AuthenticationSessionEnding ||
        state is AuthenticationUnregisterInProgress) {
      await stream.firstWhere(
        (state) =>
            state is! AuthenticationExplicitLogoutInProgress &&
            state is! AuthenticationSessionEnding &&
            state is! AuthenticationUnregisterInProgress,
      );
    }
    _lifecycleListener.dispose();
    final activeLoginCompletion = _activeLoginCompletion;
    await _emailActivation.pending;
    await _connectivitySubscription?.cancel();
    await _xmppAuthenticationFailureSubscription?.cancel();
    await _emailAuthFailureSubscription?.cancel();
    await _externalEmailAccountsSubscription?.cancel();
    await _emailHistoryImportAccountsSubscription?.cancel();
    await _cancelXmppAntiAbuseSubscriptions();
    if (activeLoginCompletion != null) {
      await activeLoginCompletion.future;
    }
    if (_foregroundListener != null) {
      foregroundServiceActive.removeListener(_foregroundListener!);
      _foregroundListener = null;
    }
    await _foregroundRuntimeController?.refreshAfterSessionEnd();
    if (_signupMigration case Future<bool> pending) await pending;
    await _credentialStore.close();
    await _emailService?.shutdown();
    _ownedHttpClient?.close();
    return super.close();
  }

  Future<void> restoreSavedLoginOnStartup({bool Function()? mayRestore}) async {
    if (_startupAutologinPaused) return;
    if (state is AuthenticationSessionEnding ||
        state is AuthenticationExplicitLogoutInProgress) {
      await stream.firstWhere(
        (value) =>
            value is! AuthenticationSessionEnding &&
            value is! AuthenticationExplicitLogoutInProgress,
      );
    }
    bool canRestore() =>
        !_startupAutologinPaused &&
        state is AuthenticationNone &&
        mayRestore?.call() != false;

    if (!canRestore()) return;
    final principal = await rememberedPrincipal();
    if (principal != null && canRestore()) {
      await login();
    }
  }

  Future<String?> rememberedPrincipal() async {
    if (_hasPendingLogoutBarrier() || !await loadRememberMeChoice()) {
      return null;
    }
    try {
      final stored = await _readStoredLoginCredentials();
      if (!stored.hasUsableCredentials ||
          validatedAccountAddress(stored.jid) != stored.jid) {
        return null;
      }
      return stored.jid;
    } on PlatformException {
      return null;
    }
  }

  Future<void> restoreForegroundAccess() async {
    if (state.allowsAuthenticatedOperations && !state.allowsForegroundAccess) {
      await login();
    }
  }

  void _setForegroundRecovery({required bool restoring, AuthMessage? failure}) {
    if (state case final AuthenticationComplete current) {
      _emit(
        current.copyWithExternalEmailAccounts(
          current.externalEmailAccounts,
          foregroundRestoring: restoring,
          foregroundFailure: failure,
          clearForegroundFailure: failure == null,
        ),
      );
    }
  }

  Future<void> _restoreForegroundAccess(_AuthenticationAttempt attempt) async {
    final current = state;
    final principal = _xmppService.myJid;
    if (!current.allowsAuthenticatedOperations ||
        current.allowsForegroundAccess ||
        principal == null) {
      return;
    }
    attempt.bindPrincipal(principal);
    _setForegroundRecovery(restoring: true);
    final generation = _emailReconnectGeneration;
    bool isCurrent() =>
        generation == _emailReconnectGeneration &&
        state.allowsAuthenticatedOperations &&
        _xmppService.myJid == principal;
    final subscription = stream.listen((_) {
      if (!isCurrent()) attempt.cancel();
    });
    try {
      final remembered = await rememberedPrincipal();
      attempt.throwIfCancelled();
      if (!isCurrent()) return;
      if (!sameNormalizedAddressValue(remembered, principal)) {
        _setForegroundRecovery(
          restoring: false,
          failure: const AuthKeyMessage(AuthMessageKey.genericError),
        );
        return;
      }
      final access = await SavedLoginStore(
        _credentialStore,
      ).readAccess(principal);
      attempt.throwIfCancelled();
      if (!isCurrent()) return;
      if (access == SavedLoginAccess.unavailable) {
        _setForegroundRecovery(
          restoring: false,
          failure: const AuthKeyMessage(AuthMessageKey.genericError),
        );
        return;
      }
      if (access == SavedLoginAccess.online) {
        attempt.startDeadline();
        await _awaitOwnedAuthentication(attempt, () async {
          if (endpointConfig.xmppEnabled) {
            await _xmppService.authenticateCurrentSession(
              principal,
              timeout: attempt.remaining(_authRequestTimeout),
              cancelled: attempt.cancelled.future,
            );
          } else {
            final email = _emailService;
            if (email == null) {
              throw const EmailProvisioningAccountUnavailableException();
            }
            await email.authenticateCurrentSession(
              principal,
              timeout: attempt.remaining(_authRequestTimeout),
              cancelled: attempt.cancelled.future,
            );
          }
        });
      }
      if (!isCurrent() || _hasPendingLogoutBarrier()) return;
      _emit(
        _completedPrincipalState(
          attempt: attempt,
          principalJid: principal,
          sessionAccess: access == SavedLoginAccess.online
              ? PrincipalSessionAccess.authenticatedOnline
              : PrincipalSessionAccess.restoredOffline,
          config: endpointConfig,
          savedLoginAvailability:
              (state as AuthenticationComplete).savedLoginAvailability,
          previous: state as AuthenticationComplete,
        ),
      );
    } on XmppAbortedException {
      return;
    } on XmppAuthenticationException {
      if (isCurrent()) await _handleXmppAuthenticationFailure(principal);
    } on EmailProvisioningException {
      if (isCurrent()) {
        _setForegroundRecovery(
          restoring: false,
          failure: const AuthKeyMessage(AuthMessageKey.emailSetupFailed),
        );
      }
    } on XmppNetworkException {
      if (isCurrent()) {
        _setForegroundRecovery(
          restoring: false,
          failure: const AuthKeyMessage(AuthMessageKey.connectionUnavailable),
        );
      }
    } on TimeoutException {
      if (isCurrent()) {
        _setForegroundRecovery(
          restoring: false,
          failure: const AuthKeyMessage(AuthMessageKey.connectionUnavailable),
        );
      }
    } on DeltaChatException {
      if (isCurrent()) {
        _setForegroundRecovery(
          restoring: false,
          failure: const AuthKeyMessage(AuthMessageKey.emailServerUnreachable),
        );
      }
    } finally {
      await subscription.cancel();
      if (state case final AuthenticationComplete complete when isCurrent()) {
        _emit(
          complete.copyWithExternalEmailAccounts(
            complete.externalEmailAccounts,
            foregroundRestoring: false,
          ),
        );
      }
    }
  }

  Future<void> login({
    String? username,
    String? password,
    bool rememberMe = true,
    bool requireEmailProvisioned = false,
    provisioning.EmailProvisioningCredentials? emailCredentials,
    AvatarUploadPayload? pendingAvatar,
    String? signupWelcomeTitle,
    String? signupWelcomeBody,
    EndpointConfig? endpointConfigOverride,
  }) async {
    username = username?.trim().toLowerCase();
    if (!_credentialStorageAvailable) {
      return;
    }
    if (state is AuthenticationExplicitLogoutInProgress) {
      return;
    }
    if (state is AuthenticationInProgress) {
      _log.fine('Ignoring login request while authentication is running.');
      return;
    }
    await _runAuthenticationAttempt(
      (attempt) => _login(
        attempt: attempt,
        username: username,
        password: password,
        rememberMe: rememberMe,
        requireEmailProvisioned: requireEmailProvisioned,
        emailCredentials: emailCredentials,
        pendingAvatar: pendingAvatar,
        signupWelcomeTitle: signupWelcomeTitle,
        signupWelcomeBody: signupWelcomeBody,
        endpointConfigOverride: endpointConfigOverride,
      ),
      backgroundOnly:
          username == null &&
          password == null &&
          _isBackgroundRestore?.call() == true,
    );
  }

  Future<void> cancelLogin(AuthenticationLogInInProgress login) async {
    final attempt = _activeAuthenticationAttempt;
    if (!identical(state, login) ||
        !login.canCancel ||
        attempt == null ||
        attempt.backgroundOnly ||
        attempt.cancelled.isCompleted) {
      return;
    }
    _startupAutologinPaused = true;
    attempt.cancel();
    _emit(login.withCancellation(LoginCancellation.requested));
    await attempt.completion.future;
  }

  AuthMessage? _loginValidationFailure({
    required String? username,
    required String? password,
    required EndpointConfig config,
  }) {
    if (username == null || password == null) {
      return const AuthKeyMessage(AuthMessageKey.usernamePasswordMismatch);
    }
    if (password.isEmpty) {
      return const AuthKeyMessage(AuthMessageKey.passwordRequired);
    }
    final accountJid = '$username@${config.domain}';
    if (HostedAccountService.isHostedAccount(accountJid) &&
        !loginUsernameIsValid(username)) {
      return const AuthKeyMessage(AuthMessageKey.invalidAccountAddress);
    }
    if (validatedAccountAddress(accountJid) != accountJid) {
      return const AuthKeyMessage(AuthMessageKey.invalidAccountAddress);
    }
    if (!config.xmppEnabled && !config.smtpEnabled) {
      return const AuthKeyMessage(AuthMessageKey.enableXmppOrSmtp);
    }
    try {
      config.validateForSubmission();
      if (config.xmppEnabled) HostedTransport.xmpp.stagingEndpoint(accountJid);
      if (config.smtpEnabled) {
        HostedTransport.imap.stagingEndpoint(accountJid);
        HostedTransport.smtp.stagingEndpoint(accountJid);
      }
    } on FormatException {
      return const AuthKeyMessage(AuthMessageKey.invalidEndpoint);
    }
    return null;
  }

  void _emitSubmissionFailure(
    AuthMessage failure, {
    required EndpointConfig config,
    bool fromSignup = false,
  }) {
    if (state case final AuthenticationComplete current) {
      _emit(
        current.copyWithExternalEmailAccounts(
          current.externalEmailAccounts,
          foregroundFailure: failure,
          foregroundRestoring: false,
        ),
      );
    } else {
      _emit(
        fromSignup
            ? AuthenticationSignupFailure(failure, config: config)
            : AuthenticationFailure(failure, config: config),
      );
    }
  }

  Future<void> _login({
    required _AuthenticationAttempt attempt,
    String? username,
    String? password,
    bool rememberMe = true,
    bool requireEmailProvisioned = false,
    provisioning.EmailProvisioningCredentials? emailCredentials,
    AvatarUploadPayload? pendingAvatar,
    String? signupWelcomeTitle,
    String? signupWelcomeBody,
    EndpointConfig? endpointConfigOverride,
  }) async {
    if (_requiredCleanup case final pending?) {
      _emit(AuthenticationFailure(pending));
      return;
    }
    try {
      if (state.allowsAuthenticatedOperations &&
          username == null &&
          password == null) {
        if (!state.allowsForegroundAccess && !attempt.backgroundOnly) {
          await _restoreForegroundAccess(attempt);
        }
        return;
      }
      if (username != null || password != null) {
        final failure = _loginValidationFailure(
          username: username,
          password: password,
          config: endpointConfigOverride ?? endpointConfig,
        );
        if (failure != null) {
          _emitSubmissionFailure(
            failure,
            config: endpointConfigOverride ?? endpointConfig,
          );
          return;
        }
      }
      if (state.allowsAuthenticatedOperations &&
          (username != null || password != null)) {
        await _endAuthenticationSession(
          reason: _AuthenticationSessionEndReason.automaticLogout,
          expectedJid: _xmppService.myJid,
        );
        if (state.allowsAuthenticatedOperations ||
            state is AuthenticationSessionEnding) {
          return;
        }
      }
      final terminalState = await _performLogin(
        attempt: attempt,
        username: username,
        password: password,
        rememberMe: rememberMe,
        requireEmailProvisioned: requireEmailProvisioned,
        emailCredentials: emailCredentials,
        pendingAvatar: pendingAvatar,
        signupWelcomeTitle: signupWelcomeTitle,
        signupWelcomeBody: signupWelcomeBody,
        endpointConfigOverride: endpointConfigOverride,
      );
      if (!identical(_activeAuthenticationAttempt, attempt)) return;
      final current = state;
      if (terminalState is AuthenticationComplete ||
          current is AuthenticationLogInInProgress &&
              current.cancellation == LoginCancellation.requested) {
        attempt.throwIfCancelled();
      }
      if (terminalState != null) {
        if (username == null && password == null) {
          _checkStoredLoginCurrent?.call();
        }
        _emit(terminalState, config: terminalState.config);
        if (terminalState is AuthenticationComplete) {
          _startupAutologinPaused = false;
          unawaited(
            _activateHostedAccount(
              accountJid: _xmppService.myJid,
              password: password,
              persistGrant: rememberMe,
            ),
          );
          if (terminalState.config.xmppEnabled && !_xmppService.connected) {
            await _reconnectXmppForStickySession(
              source: 'authentication complete',
            );
          }
          await _activateLinkedXmppAccounts(terminalState);
        }
      }
      if (attempt.backgroundOnly) {
        final backgroundGeneration = _emailReconnectGeneration;
        if (identical(_activeAuthenticationAttempt, attempt)) {
          _completeActiveLogin(attempt);
        }
        if (_isBackgroundRestore?.call() != true) {
          unawaited(restoreForegroundAccess());
        }
        await _deferredEmailProvisioningCompleter?.future;
        if (backgroundGeneration != _emailReconnectGeneration) return;
      }
      if (username == null && password == null) {
        _checkStoredLoginCurrent?.call();
      }
      await _onLoginFinished?.call(state is AuthenticationComplete);
    } on PlatformException {
      if (!identical(_activeAuthenticationAttempt, attempt) ||
          state is! AuthenticationLogInInProgress) {
        return;
      }
      _emit(
        AuthenticationFailure(
          const AuthKeyMessage(AuthMessageKey.genericError),
          config: endpointConfig,
        ),
      );
    }
  }

  Future<AuthenticationState?> _performLogin({
    required _AuthenticationAttempt attempt,
    String? username,
    String? password,
    bool rememberMe = true,
    bool requireEmailProvisioned = false,
    provisioning.EmailProvisioningCredentials? emailCredentials,
    AvatarUploadPayload? pendingAvatar,
    String? signupWelcomeTitle,
    String? signupWelcomeBody,
    EndpointConfig? endpointConfigOverride,
  }) async {
    if (kEnableDemoChats) {
      await _loginToDemoMode(attempt);
      return null;
    }
    if (state is AuthenticationLogInInProgress) {
      _log.fine('Ignoring login request while another is running.');
      return null;
    }
    final usingStoredCredentials = username == null && password == null;
    final currentConfig = endpointConfigOverride ?? endpointConfig;
    var restoreOffline = false;
    if (!usingStoredCredentials) {
      final failure = _loginValidationFailure(
        username: username,
        password: password,
        config: currentConfig,
      );
      if (failure != null) {
        return AuthenticationFailure(failure, config: currentConfig);
      }
    }
    if (endpointConfigOverride != null) {
      _configureEndpointDependencies(currentConfig);
    }
    _log.info(
      'Login requested '
      '(usingStoredCredentials: ${username == null && password == null}, '
      'xmppEnabled: ${currentConfig.xmppEnabled}, '
      'smtpEnabled: ${currentConfig.smtpEnabled})',
    );
    _lastEmailProvisioningError = null;
    final previousState = state;
    final wasAuthenticated = previousState is AuthenticationComplete;
    final fromSignup = previousState is AuthenticationSignUpInProgress;
    final loginState = AuthenticationLogInInProgress(
      fromSignup: fromSignup,
      usingStoredCredentials: usingStoredCredentials,
      cancellation: attempt.backgroundOnly
          ? LoginCancellation.unavailable
          : LoginCancellation.available,
      config: currentConfig,
    );
    if ((!wasAuthenticated || !usingStoredCredentials) &&
        previousState is! AuthenticationLogInInProgress) {
      _emit(loginState, config: currentConfig);
    }
    await _recoverAuthTransaction();
    attempt.throwIfCancelled();
    final pendingLogout = _hasPendingLogoutBarrier();
    if (pendingLogout && usingStoredCredentials) {
      _log.info('Stored login blocked by pending logout barrier.');
      return AuthenticationNone(config: currentConfig);
    }
    _StoredLoginCredentials? storedLogin;
    if (usingStoredCredentials) {
      _checkStoredLoginCurrent?.call();
      if (!await loadRememberMeChoice()) {
        return AuthenticationNone(config: currentConfig);
      }
      storedLogin = await _readStoredLoginCredentials();
      if (storedLogin.jid != null &&
          storedLogin.password != null &&
          !storedLogin.hasPreHashedFlag) {
        await persistRememberMeChoice(false);
        await _clearStoredAutologinCredentials();
        return AuthenticationFailure(
          const AuthKeyMessage(AuthMessageKey.storedCredentialsOutdated),
          config: currentConfig,
        );
      }
      if (!storedLogin.hasUsableCredentials) {
        _log.info('Login aborted due to missing stored credentials.');
        await _xmppService.disconnect();
        return AuthenticationNone(config: currentConfig);
      }
      final storedJid = storedLogin.jid;
      if (storedJid == null ||
          validatedAccountAddress(storedJid) != storedJid) {
        return AuthenticationFailure(
          const AuthKeyMessage(AuthMessageKey.invalidAccountAddress),
          config: currentConfig,
        );
      }
      if (_beforeStoredLogin != null && !await _beforeStoredLogin(storedJid)) {
        return AuthenticationNone(config: currentConfig);
      }
      _checkStoredLoginCurrent?.call();
      if (attempt.backgroundOnly) {
        restoreOffline = true;
      } else {
        final access = await SavedLoginStore(
          _credentialStore,
        ).readAccess(storedJid);
        if (access == SavedLoginAccess.unavailable) {
          return AuthenticationFailure(
            const AuthKeyMessage(AuthMessageKey.genericError),
            config: currentConfig,
          );
        }
        restoreOffline = access == SavedLoginAccess.offline;
      }
      if (await _hasPartialUnregisterJid(storedJid)) {
        _log.info(
          'Login aborted because account deletion is pending for stored credentials.',
        );
        await _xmppService.disconnect();
        return AuthenticationNone(config: currentConfig);
      }
    }
    final backoffMessage = _loginBackoffMessage();
    if (backoffMessage != null) {
      return AuthenticationFailure(backoffMessage, config: currentConfig);
    }
    final config = currentConfig;
    final shouldSkipLogin =
        usingStoredCredentials &&
        previousState is AuthenticationComplete &&
        _xmppService.connected &&
        _hasEmailReconnectContext(config);
    if (shouldSkipLogin) {
      return null;
    }
    final xmppEnabled = config.xmppEnabled;
    final smtpEnabled = config.smtpEnabled;
    if (!xmppEnabled && !smtpEnabled) {
      return AuthenticationFailure(
        const AuthKeyMessage(AuthMessageKey.enableXmppOrSmtp),
        config: currentConfig,
      );
    }
    if ((username == null) != (password == null)) {
      return AuthenticationFailure(
        const AuthKeyMessage(AuthMessageKey.usernamePasswordMismatch),
        config: currentConfig,
      );
    }
    storedLogin ??= await _readStoredLoginCredentials();
    var credentialDisposition = _CredentialDisposition.keep;

    late final String accountJid;
    late final String provisioningPasswordCandidate;
    var passwordPreHashed = false;
    if (usingStoredCredentials) {
      final loginFromStore = storedLogin;
      accountJid = loginFromStore.jid!;
      provisioningPasswordCandidate = loginFromStore.password!;
      await loadPasswordWasSkippedChoice();
      passwordPreHashed = loginFromStore.passwordPreHashed!;
    } else {
      accountJid = '$username@${config.domain}';
      provisioningPasswordCandidate = password!;
    }

    attempt.bindPrincipal(accountJid);
    attempt.throwIfCancelled();
    final cleanup = await _credentialStore.readResult(
      key: _databaseCleanupKey(accountJid),
    );
    if (cleanup is CredentialReadFailure) {
      return AuthenticationFailure(
        const AuthKeyMessage(AuthMessageKey.credentialStorageUnavailable),
        config: currentConfig,
      );
    }
    if (cleanup is CredentialReadValue) {
      if (usingStoredCredentials ||
          _cleanupRecord(cleanup.value)?.length == 3) {
        return AuthenticationFailure(
          AuthLocalCleanup(accountJid),
          config: config,
        );
      }
      if (!await _finishLocalCleanup(accountJid, cleanup.value)) {
        return AuthenticationFailure(
          _deletionFailureFor(accountJid),
          config: config,
        );
      }
    }
    final completionAccess = attempt.backgroundOnly
        ? PrincipalSessionAccess.backgroundOnly
        : restoreOffline
        ? PrincipalSessionAccess.restoredOffline
        : PrincipalSessionAccess.authenticatedOnline;
    final _DatabaseSecrets storedSecrets;
    try {
      storedSecrets = await _readDatabaseSecrets(
        accountJid,
        failOnReadError: true,
        savedJid: storedLogin.jid,
      );
    } on FormatException {
      return AuthenticationFailure(
        const AuthKeyMessage(AuthMessageKey.missingDatabaseSecrets),
        config: currentConfig,
      );
    } on PlatformException {
      _log.warning('Failed to read database secrets.');
      return AuthenticationFailure(
        const AuthKeyMessage(AuthMessageKey.genericError),
        config: currentConfig,
      );
    }
    final hasStoredDatabaseSecrets = storedSecrets.hasSecrets;
    if (usingStoredCredentials) _checkStoredLoginCurrent?.call();
    if (!hasStoredDatabaseSecrets &&
        (usingStoredCredentials ||
            storedSecrets.prefix != null ||
            storedLogin.matches(accountJid))) {
      if (usingStoredCredentials) {
        await persistRememberMeChoice(false);
        await _xmppService.disconnect();
      }
      return AuthenticationFailure(
        const AuthKeyMessage(AuthMessageKey.missingDatabaseSecrets),
        config: currentConfig,
      );
    }

    final deletionKey = _deletionKey(accountJid);
    switch (await _credentialStore.readResult(key: deletionKey)) {
      case CredentialReadAbsent():
        break;
      case CredentialReadFailure():
        return AuthenticationFailure(
          const AuthKeyMessage(AuthMessageKey.credentialStorageUnavailable),
          config: config,
        );
      case CredentialReadValue(:final value):
        final prefix = storedSecrets.prefix;
        var scope = value;
        if (_cleanupRecord(value) case [
          final String server,
          final String record,
          final String token,
        ] when token != 'xmpp') {
          if (_logoutBarrierStore.deletionConfirmed(token)) {
            _unrecordedCleanup = (jid: accountJid, record: record);
            return AuthenticationFailure(
              AuthLocalCleanup(accountJid),
              config: config,
            );
          }
          scope = server;
        }
        if (usingStoredCredentials ||
            fromSignup ||
            !xmppEnabled ||
            prefix == null ||
            scope != _deletionRecord(config, prefix)) {
          return AuthenticationFailure(
            _deletionFailureFor(accountJid),
            config: config,
          );
        }
        attempt.verification = (
          key: deletionKey,
          failure: _deletionFailureFor(accountJid).key,
        );
    }
    if (!fromSignup && !isAxiImAccountAddress(accountJid)) {
      if (!await _ensureSignupMigration() && smtpEnabled) {
        return AuthenticationFailure(
          const AuthKeyMessage(AuthMessageKey.credentialStorageUnavailable),
          config: config,
        );
      }
      final key = _signupVerificationKey(accountJid);
      switch (await _credentialStore.readResult(key: key)) {
        case CredentialReadAbsent():
          break;
        case CredentialReadFailure():
          return AuthenticationFailure(
            const AuthKeyMessage(AuthMessageKey.credentialStorageUnavailable),
            config: config,
          );
        case CredentialReadValue(:final value):
          if (value == _legacySignup && !smtpEnabled) break;
          if (usingStoredCredentials ||
              !xmppEnabled ||
              !smtpEnabled ||
              (value != _legacySignup && value != _accountServers(config))) {
            return AuthenticationFailure(
              const AuthKeyMessage(AuthMessageKey.signupContactAdmin),
              config: config,
            );
          }
          if (attempt.verification != null) {
            return AuthenticationFailure(
              _deletionFailureFor(accountJid),
              config: config,
            );
          }
          attempt.verification = (
            key: key,
            failure: AuthMessageKey.signupContactAdmin,
          );
      }
    }

    final verification = attempt.verification;
    final fallbackEmailPassword = passwordPreHashed
        ? null
        : provisioningPasswordCandidate;
    var emailPassword = emailCredentials?.password ?? fallbackEmailPassword;
    final String ensuredDatabasePrefix;
    final String ensuredDatabasePassphrase;
    if (hasStoredDatabaseSecrets) {
      ensuredDatabasePrefix = storedSecrets.prefix!;
      ensuredDatabasePassphrase = storedSecrets.passphrase!;
    } else {
      ensuredDatabasePrefix = generateRandomString(length: 8);
      ensuredDatabasePassphrase = generateRandomString();
    }

    String? effectivePassword = provisioningPasswordCandidate;
    await _startAuthTransaction(
      jid: accountJid,
      clearCredentialsOnFailure: credentialDisposition.shouldWipe,
    );

    var authenticationCommitted = false;
    Completer<void>? deferredEmailProvisioningCompleter;
    try {
      attempt.throwIfCancelled();
      attempt.ownsPrincipalSession = true;
      attempt.startDeadline();
      final emailService = smtpEnabled ? _emailService : null;
      final requireMailAuthentication =
          !restoreOffline &&
          (!xmppEnabled || smtpEnabled && verification != null);
      if (requireMailAuthentication && emailService == null) {
        return AuthenticationFailure(
          attempt.mailFailure(AuthMessageKey.emailSetupFailed),
          config: currentConfig,
        );
      }
      if (emailPassword == null && emailService != null) {
        final existing = await emailService.currentAccount(accountJid);
        emailPassword = existing?.password;
      }
      if (!xmppEnabled && (emailPassword == null || emailPassword.isEmpty)) {
        return AuthenticationFailure(
          const AuthKeyMessage(AuthMessageKey.emailPasswordMissing),
          config: currentConfig,
        );
      }

      final enforceEmailProvisioning =
          requireEmailProvisioned ||
          verification != null ||
          fromSignup ||
          (pendingLogout && !xmppEnabled) ||
          (!xmppEnabled && (!usingStoredCredentials || !restoreOffline));
      final emailProvisioningMode = enforceEmailProvisioning
          ? _EmailProvisioningMode.blocking
          : _EmailProvisioningMode.deferred;

      void applyEmailSessionCredentials() {
        if (smtpEnabled) {
          final sessionEmailAddress = emailCredentials?.email ?? accountJid;
          emailService?.cacheSessionCredentials(
            address: sessionEmailAddress,
            password: emailPassword,
          );
        } else {
          emailService?.clearSessionCredentials();
        }
      }

      applyEmailSessionCredentials();

      if (xmppEnabled) {
        try {
          if (usingStoredCredentials && !wasAuthenticated && restoreOffline) {
            await _beforeXmppConnect?.call(accountJid);
            _checkStoredLoginCurrent?.call();
            await _xmppService.resumeOfflineSession(
              jid: accountJid,
              databasePrefix: ensuredDatabasePrefix,
              databasePassphrase: ensuredDatabasePassphrase,
              password: effectivePassword,
              preHashed: passwordPreHashed,
              checkCurrent: _checkStoredLoginCurrent,
            );
          } else {
            effectivePassword = await _connectXmppForAuthentication(
              attempt: attempt,
              jid: accountJid,
              password: provisioningPasswordCandidate,
              databasePrefix: ensuredDatabasePrefix,
              databasePassphrase: ensuredDatabasePassphrase,
              passwordPreHashed: passwordPreHashed,
            );
            passwordPreHashed = true;
          }
          await _markXmppConnected();
        } on XmppAuthenticationException catch (_) {
          if (usingStoredCredentials && !wasAuthenticated) {
            await _suppressStoredAutologin();
            if (smtpEnabled) {
              await _cancelPendingEmailProvisioning(
                accountJid,
                clearCredentials: false,
              );
            }
          }
          await _xmppService.disconnect();
          return AuthenticationFailure(
            const AuthKeyMessage(AuthMessageKey.invalidCredentials),
            config: currentConfig,
          );
        } on XmppNetworkException catch (error) {
          final canResumeOffline =
              usingStoredCredentials &&
              hasStoredDatabaseSecrets &&
              (wasAuthenticated || restoreOffline);
          if (canResumeOffline) {
            final resumeResult = await _resumeOfflineLogin(
              attempt: attempt,
              sessionAccess: previousState is AuthenticationComplete
                  ? previousState.sessionAccess
                  : completionAccess,
              config: config,
              jid: accountJid,
              databasePrefix: ensuredDatabasePrefix,
              databasePassphrase: ensuredDatabasePassphrase,
              rememberMe: rememberMe,
              password: effectivePassword,
              passwordPreHashed: passwordPreHashed,
              emailPassword: emailPassword,
              emailCredentials: emailCredentials,
              enforceEmailProvisioning: enforceEmailProvisioning,
              pendingAvatar: pendingAvatar,
            );
            if (resumeResult.result.isResumed) {
              authenticationCommitted = true;
              return resumeResult.completedState;
            }
            if (resumeResult.result.shouldWipeCredentials) {
              credentialDisposition =
                  _CredentialDisposition.wipeLoginCredentials;
              await _updateAuthTransactionCredentialClearance(true);
            }
          }
          _log.warning('Network/XMPP error during login', error);
          await _xmppService.disconnect();
          return AuthenticationFailure(
            const AuthKeyMessage(AuthMessageKey.connectionUnavailable),
            config: currentConfig,
          );
        } on XmppAlreadyConnectedException catch (_) {
          if (verification != null) {
            return AuthenticationFailure(
              AuthKeyMessage(verification.failure),
              config: config,
            );
          }
          _log.fine('Re-auth attempted while already connected, proceeding.');
          await _markXmppConnected();
          final saltedPassword = _xmppService.saltedPassword;
          if (saltedPassword != null && saltedPassword.isNotEmpty) {
            effectivePassword = saltedPassword;
            passwordPreHashed = true;
          } else {
            effectivePassword = provisioningPasswordCandidate;
          }
        } on BackgroundRestoreCancelled {
          rethrow;
        } on Exception catch (error) {
          if (_looksLikeStorageLock(error)) {
            _log.warning('Storage lock detected during login.', error);
            await _xmppService.disconnect();
            return AuthenticationFailure(
              const AuthKeyMessage(AuthMessageKey.storageLocked),
              config: currentConfig,
            );
          }
          final canResumeOffline =
              usingStoredCredentials &&
              hasStoredDatabaseSecrets &&
              (wasAuthenticated || restoreOffline) &&
              _looksLikeConnectivityError(error);
          if (canResumeOffline) {
            final resumeResult = await _resumeOfflineLogin(
              attempt: attempt,
              sessionAccess: previousState is AuthenticationComplete
                  ? previousState.sessionAccess
                  : completionAccess,
              config: config,
              jid: accountJid,
              databasePrefix: ensuredDatabasePrefix,
              databasePassphrase: ensuredDatabasePassphrase,
              rememberMe: rememberMe,
              password: effectivePassword,
              passwordPreHashed: passwordPreHashed,
              emailPassword: emailPassword,
              emailCredentials: emailCredentials,
              enforceEmailProvisioning: enforceEmailProvisioning,
              pendingAvatar: pendingAvatar,
            );
            if (resumeResult.result.isResumed) {
              authenticationCommitted = true;
              return resumeResult.completedState;
            }
            if (resumeResult.result.shouldWipeCredentials) {
              credentialDisposition =
                  _CredentialDisposition.wipeLoginCredentials;
              await _updateAuthTransactionCredentialClearance(true);
            }
          }
          _log.severe(error);
          await _xmppService.disconnect();
          return AuthenticationFailure(
            AuthKeyMessage(
              _looksLikeConnectivityError(error)
                  ? AuthMessageKey.connectionUnavailable
                  : AuthMessageKey.genericError,
            ),
            config: currentConfig,
          );
        }
      } else {
        await _xmppService.resumeOfflineSession(
          jid: accountJid,
          databasePrefix: ensuredDatabasePrefix,
          databasePassphrase: ensuredDatabasePassphrase,
          checkCurrent: usingStoredCredentials
              ? _checkStoredLoginCurrent
              : null,
        );
        await _markXmppConnected();
        effectivePassword = provisioningPasswordCandidate;
      }

      final allowOfflineEmail = !enforceEmailProvisioning;
      Future<AuthenticationState> finishLogin() async {
        attempt.throwIfCancelled();
        if (usingStoredCredentials) _checkStoredLoginCurrent?.call();
        if (storedSecrets.needsCanonicalPrefix &&
            !await _persistDatabaseSecrets(
              jid: accountJid,
              prefix: ensuredDatabasePrefix,
              newPassphrase: hasStoredDatabaseSecrets
                  ? null
                  : ensuredDatabasePassphrase,
            )) {
          return AuthenticationFailure(
            const AuthKeyMessage(AuthMessageKey.genericError),
            config: currentConfig,
          );
        }
        await _onLocalSessionReady?.call(accountJid, config);
        if (usingStoredCredentials) _checkStoredLoginCurrent?.call();
        attempt.throwIfCancelled();
        if (!usingStoredCredentials) {
          credentialDisposition = _CredentialDisposition.wipeLoginCredentials;
          await _updateAuthTransactionCredentialClearance(true);
        }
        final completedState = await _finalizeAuthentication(
          attempt: attempt,
          sessionAccess: completionAccess,
          loginToReplace: usingStoredCredentials ? null : storedLogin,
          config: config,
          jid: accountJid,
          rememberMe: rememberMe,
          fromSignup: fromSignup,
          reportRememberMePersistenceFailure:
              !usingStoredCredentials && !wasAuthenticated,
          password: effectivePassword,
          passwordPreHashed: passwordPreHashed,
          pendingAvatar: pendingAvatar,
          signupWelcomeTitle: signupWelcomeTitle,
          signupWelcomeBody: signupWelcomeBody,
        );
        authenticationCommitted = true;
        return completedState;
      }

      if (emailProvisioningMode.isDeferred) {
        deferredEmailProvisioningCompleter = Completer<void>();
        _deferredEmailProvisioningCompleter =
            deferredEmailProvisioningCompleter;
        _emailService?.registerDeferredSetup(
          jid: accountJid,
          completion: deferredEmailProvisioningCompleter.future,
        );
        final emailReconnectGeneration = _emailReconnectGeneration;
        final completedState = await finishLogin();
        if (completedState is! AuthenticationComplete) return completedState;
        Future<void>(() async {
          try {
            await _provisionEmailWithRetry(
              databasePrefix: ensuredDatabasePrefix,
              databasePassphrase: ensuredDatabasePassphrase,
              jid: accountJid,
              enforceProvisioning: enforceEmailProvisioning,
              emailPassword: emailPassword,
              emailCredentials: emailCredentials,
              persistCredentials: rememberMe,
              allowOfflineOnRecoverable: allowOfflineEmail,
              allowRetries: !hasStoredDatabaseSecrets,
              mode: emailProvisioningMode,
              emailReconnectGeneration: emailReconnectGeneration,
            );
          } on Exception catch (error, stackTrace) {
            _log.warning(
              'Deferred email provisioning failed',
              error,
              stackTrace,
            );
          } finally {
            if (identical(
              _deferredEmailProvisioningCompleter,
              deferredEmailProvisioningCompleter,
            )) {
              _deferredEmailProvisioningCompleter = null;
            }
            if (!deferredEmailProvisioningCompleter!.isCompleted) {
              deferredEmailProvisioningCompleter.complete();
            }
            if (_emailReconnectGenerationIsCurrent(emailReconnectGeneration) &&
                state.allowsAuthenticatedOperations &&
                _xmppService.connectionState == ConnectionState.connected &&
                sameNormalizedAddressValue(_xmppService.myJid, accountJid)) {
              unawaited(
                _resumeEmailReconnectIfPossible(
                  jid: accountJid,
                  requireStoredCredentials: false,
                  emailReconnectGeneration: emailReconnectGeneration,
                ),
              );
            }
          }
        });
        return completedState;
      }

      final emailReconnectGeneration = _emailReconnectGeneration;
      Future<_ProvisioningStatus> provisioningWork() async {
        final status = await _provisionEmailWithRetry(
          databasePrefix: ensuredDatabasePrefix,
          databasePassphrase: ensuredDatabasePassphrase,
          jid: accountJid,
          enforceProvisioning: enforceEmailProvisioning,
          emailPassword: emailPassword,
          emailCredentials: emailCredentials,
          persistCredentials: usingStoredCredentials && rememberMe,
          allowOfflineOnRecoverable: allowOfflineEmail,
          allowRetries: verification == null && !hasStoredDatabaseSecrets,
          mode: emailProvisioningMode,
          emailReconnectGeneration: emailReconnectGeneration,
        );
        if (requireMailAuthentication &&
            status == _ProvisioningStatus.pendingRecoverable) {
          return _ProvisioningStatus.blockedTransient;
        }
        if (status == _ProvisioningStatus.ready &&
            requireMailAuthentication &&
            emailService != null) {
          await emailService.authenticateCurrentSession(
            accountJid,
            timeout: attempt.remaining(_authRequestTimeout),
            cancelled: attempt.cancelled.future,
          );
        }
        return status;
      }

      AuthenticationFailure mailSetupFailure([
        AuthMessageKey message = AuthMessageKey.emailSetupFailed,
      ]) => AuthenticationFailure(
        attempt.mailFailure(message),
        config: currentConfig,
      );

      final _ProvisioningStatus provisioningStatus;
      try {
        provisioningStatus = await _awaitOwnedAuthentication(
          attempt,
          provisioningWork,
        );
      } on TimeoutException {
        return mailSetupFailure(AuthMessageKey.connectionUnavailable);
      } on DeltaAuthException {
        if (usingStoredCredentials) {
          await _suppressStoredAutologin();
        }
        return mailSetupFailure(AuthMessageKey.emailAuthFailed);
      } on EmailServiceMissingRecipientMetadataException {
        return mailSetupFailure();
      } on ExternalEmailAccountFailure {
        return mailSetupFailure();
      } on EmailProvisioningException {
        return mailSetupFailure();
      }
      if (provisioningStatus.shouldAbort) {
        if (usingStoredCredentials &&
            provisioningStatus.shouldWipeCredentials) {
          credentialDisposition = _CredentialDisposition.wipeLoginCredentials;
          await _updateAuthTransactionCredentialClearance(true);
        }
        _log.warning('Email provisioning failed; aborting authentication.');
        await _xmppService.disconnect();
        if (verification != null) return mailSetupFailure();
        return AuthenticationFailure(
          _lastEmailProvisioningError != null
              ? AuthKeyMessage(
                  _authMessageKeyForEmailProvisioningFailure(
                    _lastEmailProvisioningError!,
                  ),
                )
              : AuthKeyMessage(
                  provisioningStatus == _ProvisioningStatus.blockedTransient
                      ? AuthMessageKey.emailServerUnreachable
                      : AuthMessageKey.emailSetupFailed,
                ),
          config: currentConfig,
        );
      }

      if (verification != null) {
        attempt.throwIfCancelled();
        if (endpointConfig != config ||
            !sameNormalizedAddressValue(_xmppService.myJid, accountJid)) {
          return AuthenticationFailure(
            AuthKeyMessage(verification.failure),
            config: config,
          );
        }
        if (!await _deleteAndConfirm(verification.key)) {
          return AuthenticationFailure(
            const AuthKeyMessage(AuthMessageKey.credentialStorageUnavailable),
            config: config,
          );
        }
        if (verification.key == deletionKey &&
            _hostedDelete?.email == normalizedAddressValue(accountJid)) {
          _hostedDelete = null;
        }
      }
      return await finishLogin();
    } finally {
      if (!authenticationCommitted) {
        await _rollbackAuthTransaction(
          clearCredentials: credentialDisposition.shouldWipe,
          jid: accountJid,
        );
        if (identical(
          _deferredEmailProvisioningCompleter,
          deferredEmailProvisioningCompleter,
        )) {
          _deferredEmailProvisioningCompleter = null;
        }
        if (deferredEmailProvisioningCompleter != null &&
            !deferredEmailProvisioningCompleter.isCompleted) {
          deferredEmailProvisioningCompleter.complete();
        }
      }
    }
  }

  Future<void> _loginToDemoMode(_AuthenticationAttempt attempt) async {
    if (state is AuthenticationInProgress) {
      return;
    }
    if (state.allowsAuthenticatedOperations &&
        _xmppService.myJid == kDemoSelfJid) {
      return;
    }
    try {
      if (state is! AuthenticationInProgress &&
          !state.allowsAuthenticatedOperations) {
        _emit(
          AuthenticationLogInInProgress(
            cancellation: LoginCancellation.unavailable,
            config: endpointConfig,
          ),
        );
      }
      attempt.bindPrincipal(kDemoSelfJid);
      await _recoverAuthTransaction();
      final demoDomain =
          addressDomainPart(kDemoSelfJid) ?? EndpointConfig.defaultDomain;
      final demoConfig = EndpointConfig(
        domain: demoDomain,
        xmppEnabled: false,
        smtpEnabled: false,
      );
      if (endpointConfig != demoConfig) {
        _handleEndpointConfigUpdated(demoConfig);
      }
      attempt.throwIfCancelled();
      attempt.ownsPrincipalSession = true;
      await _xmppService.resumeOfflineSession(
        jid: kDemoSelfJid,
        databasePrefix: kDemoDatabasePrefix,
        databasePassphrase: kDemoDatabasePassphrase,
      );
      await _markXmppConnected();
      await _onLocalSessionReady?.call(kDemoSelfJid, demoConfig);
      _emit(
        _completedPrincipalState(
          attempt: attempt,
          principalJid: kDemoSelfJid,
          sessionAccess: PrincipalSessionAccess.demo,
          savedLoginAvailability: .rememberMeOff,
          config: demoConfig,
        ),
      );
      await _onLoginFinished?.call(true);
    } on BackgroundRestoreCancelled {
      rethrow;
    } on Exception catch (error, stackTrace) {
      _log.warning('Failed to start demo session', error, stackTrace);
      _emit(
        const AuthenticationFailure(
          AuthKeyMessage(AuthMessageKey.demoModeFailed),
        ),
      );
    }
  }

  Future<void> _cancelPendingEmailProvisioning(
    String jid, {
    required bool clearCredentials,
  }) async {
    final emailService = _emailService;
    if (emailService == null) {
      return;
    }
    try {
      await emailService.shutdown(jid: jid, clearCredentials: clearCredentials);
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Failed to clean up email provisioning after aborted login',
        error,
        stackTrace,
      );
    }
  }

  Future<({AuthenticationComplete? completedState, _ResumeResult result})>
  _resumeOfflineLogin({
    required _AuthenticationAttempt attempt,
    required PrincipalSessionAccess sessionAccess,
    required EndpointConfig config,
    required String jid,
    required String databasePrefix,
    required String databasePassphrase,
    required bool rememberMe,
    required bool enforceEmailProvisioning,
    required bool passwordPreHashed,
    required AvatarUploadPayload? pendingAvatar,
    String? password,
    String? emailPassword,
    provisioning.EmailProvisioningCredentials? emailCredentials,
  }) async {
    try {
      await _xmppService.resumeOfflineSession(
        jid: jid,
        databasePrefix: databasePrefix,
        databasePassphrase: databasePassphrase,
        password: password,
        preHashed: passwordPreHashed,
        checkCurrent: _checkStoredLoginCurrent,
      );
      await _markXmppConnected();
      _checkStoredLoginCurrent?.call();
      await _onLocalSessionReady?.call(jid, config);
      _checkStoredLoginCurrent?.call();
    } on BackgroundRestoreCancelled {
      rethrow;
    } on Exception catch (error, stackTrace) {
      _log.warning('Failed to resume offline session', error, stackTrace);
      return (completedState: null, result: _ResumeResult.blockedTransient);
    }

    final emailReconnectGeneration = _emailReconnectGeneration;
    final provisioningStatus = await _provisionEmailWithRetry(
      databasePrefix: databasePrefix,
      databasePassphrase: databasePassphrase,
      jid: jid,
      enforceProvisioning: enforceEmailProvisioning,
      emailPassword: emailPassword,
      emailCredentials: emailCredentials,
      persistCredentials: rememberMe,
      allowOfflineOnRecoverable: true,
      allowRetries: false,
      mode: enforceEmailProvisioning
          ? _EmailProvisioningMode.blocking
          : _EmailProvisioningMode.deferred,
      emailReconnectGeneration: emailReconnectGeneration,
    );
    if (provisioningStatus.shouldAbort) {
      await _xmppService.disconnect();
      if (provisioningStatus.shouldWipeCredentials) {
        return (completedState: null, result: _ResumeResult.blockedFatal);
      }
      return (completedState: null, result: _ResumeResult.blockedTransient);
    }

    return (
      completedState: await _finalizeAuthentication(
        attempt: attempt,
        sessionAccess: sessionAccess,
        loginToReplace: null,
        config: config,
        jid: jid,
        rememberMe: rememberMe,
        reportRememberMePersistenceFailure: false,
        password: password,
        passwordPreHashed: passwordPreHashed,
        pendingAvatar: pendingAvatar,
      ),
      result: _ResumeResult.resumed,
    );
  }

  Future<_ProvisioningStatus> _provisionEmailWithRetry({
    required String databasePrefix,
    required String databasePassphrase,
    required String jid,
    required bool enforceProvisioning,
    required bool allowOfflineOnRecoverable,
    required bool allowRetries,
    required _EmailProvisioningMode mode,
    required int emailReconnectGeneration,
    String? emailPassword,
    provisioning.EmailProvisioningCredentials? emailCredentials,
    bool persistCredentials = true,
  }) async {
    const maxAttempts = 2;
    const maxDuration = Duration(seconds: 20);
    const initialDelay = Duration(seconds: 2);
    const maxDelay = Duration(seconds: 8);
    var attempts = 0;
    var delay = initialDelay;
    final start = DateTime.timestamp();
    while (true) {
      if (!_emailReconnectGenerationIsCurrent(emailReconnectGeneration)) {
        return _ProvisioningStatus.blockedTransient;
      }
      final status = await _ensureEmailProvisioned(
        databasePrefix: databasePrefix,
        databasePassphrase: databasePassphrase,
        jid: jid,
        enforceProvisioning: enforceProvisioning,
        allowOfflineOnRecoverable: allowOfflineOnRecoverable,
        mode: mode,
        emailPassword: emailPassword,
        emailCredentials: emailCredentials,
        persistCredentials: persistCredentials,
        emailReconnectGeneration: emailReconnectGeneration,
      );
      if (status == _ProvisioningStatus.ready || status.shouldAbort) {
        return status;
      }
      if (allowOfflineOnRecoverable) {
        return _ProvisioningStatus.ready;
      }
      if (!allowRetries) {
        return status;
      }
      attempts += 1;
      final elapsed = DateTime.timestamp().difference(start);
      if (attempts >= maxAttempts || elapsed >= maxDuration) {
        return _ProvisioningStatus.blockedTransient;
      }
      await Future<void>.delayed(delay);
      final nextDelayMs = delay.inMilliseconds * 2;
      delay = Duration(
        milliseconds: nextDelayMs.clamp(
          initialDelay.inMilliseconds,
          maxDelay.inMilliseconds,
        ),
      );
    }
  }

  Future<_ProvisioningStatus> _ensureEmailProvisioned({
    required String databasePrefix,
    required String databasePassphrase,
    required String jid,
    required bool enforceProvisioning,
    required bool allowOfflineOnRecoverable,
    required _EmailProvisioningMode mode,
    String? emailPassword,
    provisioning.EmailProvisioningCredentials? emailCredentials,
    String? addressOverride,
    bool persistCredentials = true,
    bool retryUnfinishedSetup = false,
    bool allowAutoLogout = true,
    int? emailReconnectGeneration,
  }) async {
    if (!_emailReconnectGenerationIsCurrent(emailReconnectGeneration)) {
      return _ProvisioningStatus.blockedTransient;
    }
    if (!endpointConfig.smtpEnabled) {
      return _ProvisioningStatus.ready;
    }
    if ((!mode.isBlocking && await _emailRecoveryBlocked(jid)) ||
        !_emailReconnectGenerationIsCurrent(emailReconnectGeneration)) {
      return _ProvisioningStatus.blockedTransient;
    }
    final emailService = _emailService;
    if (emailService == null) {
      return _ProvisioningStatus.ready;
    }
    var provisioningPassword = emailPassword;
    if (provisioningPassword != null && provisioningPassword.isEmpty) {
      provisioningPassword = null;
    }
    if (provisioningPassword == null) {
      final existing = await emailService.currentAccount(jid);
      if (!_emailReconnectGenerationIsCurrent(emailReconnectGeneration)) {
        return _ProvisioningStatus.blockedTransient;
      }
      provisioningPassword = existing?.password;
    }
    if (provisioningPassword == null && enforceProvisioning) {
      if (!mode.isBlocking || state is AuthenticationComplete) {
        _log.warning('Email password missing during silent re-auth.');
      }
      return _ProvisioningStatus.blockedTransient;
    }
    final addressOverrideValue = addressOverride ?? emailCredentials?.email;
    try {
      if (!retryUnfinishedSetup ||
          !await emailService.retryUnfinishedSetup(jid: jid)) {
        await emailService.ensureProvisioned(
          databasePrefix: databasePrefix,
          databasePassphrase: databasePassphrase,
          jid: jid,
          passwordOverride: provisioningPassword,
          addressOverride: addressOverrideValue,
          persistCredentials: persistCredentials,
        );
      }
      if (!_emailReconnectGenerationIsCurrent(emailReconnectGeneration)) {
        return _ProvisioningStatus.blockedTransient;
      }
      _lastEmailProvisioningError = null;
      await _markSmtpProvisioned();
      if (!_emailReconnectGenerationIsCurrent(emailReconnectGeneration)) {
        return _ProvisioningStatus.blockedTransient;
      }
      return _ProvisioningStatus.ready;
    } on EmailProvisioningException catch (error) {
      if (!_emailReconnectGenerationIsCurrent(emailReconnectGeneration)) {
        return _ProvisioningStatus.blockedTransient;
      }
      if (error is EmailProvisioningAuthenticationFailedException) {
        _lastEmailProvisioningError = error;
        if (!allowAutoLogout) return _ProvisioningStatus.blockedFatal;
        final active = _activeAuthenticationAttempt;
        if (state is AuthenticationInProgress &&
            active != null &&
            active.principalJid == jid) {
          active.reject(active.mailFailure(AuthMessageKey.emailAuthFailed));
          throw const BackgroundRestoreCancelled();
        }
        await _endAuthenticationSession(
          reason: _AuthenticationSessionEndReason.emailAuthenticationFailure,
          expectedJid: jid,
          expectedGeneration: emailReconnectGeneration,
          failureMessage: const AuthKeyMessage(AuthMessageKey.emailAuthFailed),
        );
        return _ProvisioningStatus.blockedFatal;
      }
      if (!enforceProvisioning && allowOfflineOnRecoverable) {
        _log.warning('Email provisioning deferred; continuing offline: $error');
        _lastEmailProvisioningError = error;
        return _ProvisioningStatus.pendingRecoverable;
      }
      final shouldWipeCredentials = error.shouldWipeCredentials;
      final shouldAbort =
          shouldWipeCredentials ||
          (enforceProvisioning && !error.isRecoverable);
      if (shouldAbort) {
        if (!shouldWipeCredentials && allowOfflineOnRecoverable) {
          _log.warning(
            'Email provisioning deferred; continuing offline: $error',
          );
          _lastEmailProvisioningError = error;
          return _ProvisioningStatus.pendingRecoverable;
        }
        _lastEmailProvisioningError = error;
        if (!mode.isBlocking || state is AuthenticationComplete) {
          _log.warning('Email provisioning failed silently: $error');
        }
        await _cancelPendingEmailProvisioning(
          jid,
          clearCredentials: shouldWipeCredentials,
        );
        if (mode.isBlocking) {
          await _xmppService.disconnect();
        }
        return shouldWipeCredentials
            ? _ProvisioningStatus.blockedFatal
            : _ProvisioningStatus.blockedTransient;
      }
      _log.warning('Email provisioning pending: $error');
      _lastEmailProvisioningError = error;
      return _ProvisioningStatus.pendingRecoverable;
    } on EmailServiceException catch (error, stackTrace) {
      if (!_emailReconnectGenerationIsCurrent(emailReconnectGeneration)) {
        return _ProvisioningStatus.blockedTransient;
      }
      _log.warning('Email provisioning failed', error, stackTrace);
      if (enforceProvisioning) {
        if (allowOfflineOnRecoverable) {
          _log.warning(
            'Email provisioning deferred due to recoverable error; '
            'continuing offline.',
          );
          _lastEmailProvisioningError = null;
          return _ProvisioningStatus.pendingRecoverable;
        }
        if (!mode.isBlocking || state is AuthenticationComplete) {
          _log.warning('Silent re-auth email provisioning deferred.');
        }
        await _cancelPendingEmailProvisioning(jid, clearCredentials: false);
        if (mode.isBlocking) {
          await _xmppService.disconnect();
        }
        return _ProvisioningStatus.blockedTransient;
      }
      return _ProvisioningStatus.pendingRecoverable;
    }
  }

  AuthMessageKey _authMessageKeyForEmailProvisioningFailure(
    EmailProvisioningException error,
  ) => switch (error) {
    EmailProvisioningMissingPasswordException() =>
      AuthMessageKey.emailPasswordMissing,
    EmailProvisioningNetworkUnavailableException() ||
    EmailProvisioningTimeoutException() => AuthMessageKey.connectionUnavailable,
    EmailProvisioningAuthenticationFailedException() =>
      AuthMessageKey.emailAuthFailed,
    EmailProvisioningMissingAddressException() ||
    EmailProvisioningInitializationException() ||
    EmailProvisioningAccountUnavailableException() ||
    EmailProvisioningConfigurationException() =>
      AuthMessageKey.emailSetupFailed,
  };

  Future<AuthenticationComplete> _finalizeAuthentication({
    required _AuthenticationAttempt attempt,
    required PrincipalSessionAccess sessionAccess,
    required _StoredLoginCredentials? loginToReplace,
    required EndpointConfig config,
    required String jid,
    required bool rememberMe,
    required bool reportRememberMePersistenceFailure,
    required String? password,
    required bool passwordPreHashed,
    required AvatarUploadPayload? pendingAvatar,
    bool fromSignup = false,
    String? signupWelcomeTitle,
    String? signupWelcomeBody,
  }) async {
    attempt.throwIfCancelled();
    if (state case final AuthenticationLogInInProgress login
        when login.canCancel) {
      _emit(login.withCancellation(LoginCancellation.unavailable));
    }
    final linkedXmppCredentialsAvailable =
        await _linkedXmppAccountService
            ?.configurePrincipalCredentialPersistence(
              principalJid: jid,
              persistCredentials: rememberMe,
            ) ??
        true;
    if (fromSignup && pendingAvatar != null) {
      await _xmppService.cacheSelfAvatarDraft(
        pendingAvatar,
        waitForPublish: false,
      );
    }
    final resolvedWelcomeTitle =
        signupWelcomeTitle ?? _xmppService.localizations.authSignupWelcomeTitle;
    final resolvedWelcomeBody =
        signupWelcomeBody ??
        _xmppService.localizations.authSignupWelcomeMessage;
    if (resolvedWelcomeTitle.trim().isNotEmpty &&
        resolvedWelcomeBody.trim().isNotEmpty) {
      await _xmppService.syncSignupWelcomeMessage(
        allowInsert: true,
        title: resolvedWelcomeTitle,
        body: resolvedWelcomeBody,
      );
    }
    attempt.throwIfCancelled();
    if (!sameNormalizedAddressValue(_xmppService.myJid, jid)) {
      throw const BackgroundRestoreCancelled();
    }
    final loginSecretsPersisted =
        loginToReplace == null ||
        await _persistLoginSecrets(
          previous: loginToReplace,
          config: config,
          jid: jid,
          rememberMe: rememberMe,
          password: password,
          passwordPreHashed: passwordPreHashed,
        );
    if (!loginSecretsPersisted && !_hasPendingLogoutBarrier()) {
      await _persistPendingLogoutBarrierBestEffort();
    }
    final AuthMessage? notice = !linkedXmppCredentialsAvailable
        ? const AuthKeyMessage(
            AuthMessageKey.linkedXmppCredentialsStorageFailed,
          )
        : !loginSecretsPersisted && reportRememberMePersistenceFailure
        ? AuthKeyMessage(
            rememberMe
                ? AuthMessageKey.loginCredentialsStorageFailed
                : AuthMessageKey.credentialStorageUnavailable,
          )
        : null;
    attempt.throwIfCancelled();
    await _completeAuthTransaction();
    if (loginToReplace != null && loginSecretsPersisted) {
      try {
        if (!await _clearPendingLogoutBarrier()) {
          _log.warning(
            'Failed to clear logout barrier after fresh authentication.',
          );
        }
      } on FileSystemException catch (error, stackTrace) {
        _log.warning(
          'Logout barrier storage failed after fresh authentication.',
          error,
          stackTrace,
        );
      }
    }
    return _completedPrincipalState(
      attempt: attempt,
      principalJid: jid,
      sessionAccess: sessionAccess,
      config: config,
      fromSignup: fromSignup,
      notice: notice,
      savedLoginAvailability: !loginSecretsPersisted
          ? SavedLoginAvailability.storageUnavailable
          : rememberMe
          ? SavedLoginAvailability.available
          : SavedLoginAvailability.rememberMeOff,
    );
  }

  AuthenticationComplete _completedPrincipalState({
    required _AuthenticationAttempt attempt,
    required String principalJid,
    required PrincipalSessionAccess sessionAccess,
    required SavedLoginAvailability savedLoginAvailability,
    required EndpointConfig config,
    bool fromSignup = false,
    AuthMessage? notice,
    AuthenticationComplete? previous,
  }) {
    attempt.throwIfCancelled();
    if (!identical(_activeAuthenticationAttempt, attempt) ||
        attempt.principalJid != principalJid ||
        !sameNormalizedAddressValue(_xmppService.myJid, principalJid)) {
      throw const BackgroundRestoreCancelled();
    }
    if (sessionAccess != PrincipalSessionAccess.demo &&
        attempt.backgroundOnly !=
            (sessionAccess == PrincipalSessionAccess.backgroundOnly)) {
      throw StateError(
        'Authentication completion changed its restoration scope.',
      );
    }
    if (sessionAccess == PrincipalSessionAccess.demo && !kEnableDemoChats) {
      throw StateError('Demo access requires demo mode.');
    }
    if (previous != null) {
      return previous.copyWithExternalEmailAccounts(
        previous.externalEmailAccounts,
        sessionAccess: sessionAccess,
        savedLoginAvailability: savedLoginAvailability,
        foregroundRestoring: false,
        clearForegroundFailure: true,
      );
    }
    return fromSignup
        ? AuthenticationCompleteFromSignup(
            config: config,
            notice: notice,
            sessionAccess: sessionAccess,
            savedLoginAvailability: savedLoginAvailability,
          )
        : AuthenticationComplete(
            config: config,
            notice: notice,
            sessionAccess: sessionAccess,
            savedLoginAvailability: savedLoginAvailability,
          );
  }

  Future<void> _activateLinkedXmppAccounts(
    AuthenticationComplete completedState,
  ) async {
    final linkedXmppAccountService = _linkedXmppAccountService;
    final principalJid = _xmppService.myJid;
    if (linkedXmppAccountService == null ||
        principalJid == null ||
        !completedState.config.xmppEnabled ||
        _xmppService.demoOfflineMode) {
      return;
    }
    await linkedXmppAccountService.activate(
      principalJid: principalJid,
      foreground: _linkedXmppSessionsShouldRun(_effectiveLifecycleState),
    );
  }

  Future<void> _activateHostedAccount({
    required String? accountJid,
    required String? password,
    required bool persistGrant,
  }) async {
    final service = _hostedAccountService;
    final principal = HostedAccountService.normalizedAccountJid(accountJid);
    if (service == null ||
        principal == null ||
        _xmppService.demoOfflineMode ||
        !state.allowsAuthenticatedOperations ||
        !sameBareAddress(_xmppService.myJid, principal)) {
      return;
    }
    await service.activate(
      accountJid: principal,
      xmppPassword: password,
      persistGrant: persistGrant,
      credentialSource: _hostedCredentialsForAccount,
    );
  }

  Future<({String password, String? xmppPassword})?>
  _hostedCredentialsForAccount(String accountJid) async {
    if (!state.allowsAuthenticatedOperations ||
        !HostedAccountService.isHostedAccount(accountJid) ||
        !sameBareAddress(_xmppService.myJid, accountJid)) {
      return null;
    }
    final emailAccount = await _emailService?.currentAccount(accountJid);
    String? xmppPassword;
    try {
      final stored = await _readStoredLoginCredentials();
      if (stored.matches(accountJid) &&
          stored.passwordPreHashed == false &&
          stored.password != null &&
          stored.password!.isNotEmpty) {
        xmppPassword = stored.password;
      }
    } on PlatformException {
    }
    if (!state.allowsAuthenticatedOperations ||
        !sameBareAddress(_xmppService.myJid, accountJid)) {
      return null;
    }
    if (emailAccount != null &&
        sameBareAddress(emailAccount.address, accountJid) &&
        emailAccount.password.isNotEmpty) {
      return (password: emailAccount.password, xmppPassword: xmppPassword);
    }
    if (xmppPassword != null) {
      return (password: xmppPassword, xmppPassword: null);
    }
    return null;
  }

  Future<bool> _persistLoginSecrets({
    required _StoredLoginCredentials previous,
    required EndpointConfig config,
    required String jid,
    required bool rememberMe,
    required String? password,
    required bool passwordPreHashed,
  }) async {
    if (!rememberMe) {
      var finalized = await _credentialStore.write(
        key: rememberMeChoiceKey,
        value: false.toString(),
      );
      if (!await _clearStoredAutologinCredentials()) {
        finalized = false;
      }
      if (config.smtpEnabled) {
        final smtpCredentialsCleared = await _emailService
            ?.clearStoredCredentials(jid: jid, preserveActiveSession: true);
        if (smtpCredentialsCleared != true) {
          finalized = false;
        }
      }
      final rememberMeResult = await _credentialStore.readResult(
        key: rememberMeChoiceKey,
      );
      return finalized &&
          rememberMeResult is CredentialReadValue &&
          rememberMeResult.value == false.toString();
    }
    if (!await _clearSkippedPasswordSecrets()) return false;
    if (previous.jid != jid && !await _clearStoredPassword()) return false;
    if (!await _credentialStore.write(key: jidStorageKey, value: jid)) {
      if (previous.hasUsableCredentials &&
          previous.jid != jid &&
          await _credentialStore.read(key: jidStorageKey) == previous.jid) {
        await _persistPasswordCredentials(
          password: previous.password,
          passwordPreHashed: previous.passwordPreHashed!,
        );
      }
      return false;
    }
    if (await _credentialStore.read(key: jidStorageKey) != jid) {
      await _suppressStoredAutologin();
      return false;
    }
    var loginSecretsPersisted = true;
    if (config.smtpEnabled &&
        await _emailService?.persistSessionCredentials(jid: jid) != true) {
      loginSecretsPersisted = false;
    }
    await _persistPasswordCredentials(
      password: password,
      passwordPreHashed: passwordPreHashed,
    );
    await persistRememberMeChoice(true);
    final storedValuesMatch = await _storedCoreLoginSecretsMatch(
      jid: jid,
      password: password,
      passwordPreHashed: passwordPreHashed,
    );
    if (!storedValuesMatch) {
      await _suppressStoredLoginFor(jid);
      loginSecretsPersisted = false;
    }
    if (!loginSecretsPersisted) {
      _log.warning('Failed to persist login credentials completely.');
    }
    return loginSecretsPersisted;
  }

  Future<bool> _storeAndConfirm(
    RegisteredCredentialKey key,
    String value,
  ) async =>
      await _credentialStore.write(key: key, value: value) &&
      await _credentialStore.read(key: key) == value;

  Future<bool> _persistDatabaseSecrets({
    required String jid,
    required String prefix,
    required String? newPassphrase,
  }) async {
    if (newPassphrase != null &&
        !await _storeAndConfirm(
          databasePassphraseCredentialKey(prefix),
          newPassphrase,
        )) {
      return false;
    }
    return _storeAndConfirm(
      databasePrefixCredentialKey(_normalizeJid(jid)),
      prefix,
    );
  }

  Future<void> _persistPasswordCredentials({
    required String? password,
    required bool passwordPreHashed,
  }) async {
    if (password == null) {
      await _clearStoredPassword();
      return;
    }
    await _credentialStore.write(key: passwordStorageKey, value: password);
    await _credentialStore.write(
      key: passwordPreHashedStorageKey,
      value: passwordPreHashed.toString(),
    );
  }

  Future<bool> _storedCoreLoginSecretsMatch({
    required String jid,
    required String? password,
    required bool passwordPreHashed,
  }) async {
    if (password == null || password.isEmpty) {
      return false;
    }
    final storedValues = await Future.wait<String?>([
      _credentialStore.read(key: rememberMeChoiceKey),
      _credentialStore.read(key: jidStorageKey),
      _credentialStore.read(key: passwordStorageKey),
      _credentialStore.read(key: passwordPreHashedStorageKey),
    ]);
    final expectedValues = <String?>[
      true.toString(),
      jid,
      password,
      passwordPreHashed.toString(),
    ];
    return listEquals(storedValues, expectedValues);
  }

  bool _looksLikeConnectivityError(Object error) {
    if (error is XmppNetworkException ||
        error is provisioning.EmailProvisioningApiNetworkException ||
        error is EmailProvisioningNetworkUnavailableException ||
        error is EmailProvisioningTimeoutException ||
        error is SocketException ||
        error is TimeoutException ||
        error is HttpException ||
        error is http.ClientException) {
      return true;
    }
    if (error is XmppException && error.wrapped != null) {
      return _looksLikeConnectivityError(error.wrapped!);
    }
    return false;
  }

  bool _looksLikeStorageLock(Object error) {
    if (isHiveLockUnavailable(error)) {
      return true;
    }
    if (error is XmppException && error.wrapped != null) {
      return _looksLikeStorageLock(error.wrapped!);
    }
    return false;
  }

  Future<void> _handleEmailAuthFailure(
    EmailAuthenticationFailure failure,
  ) async {
    if (_emailService?.isCurrentAuthenticationFailure(failure) != true ||
        failure.evidence.outcome != DeltaAuthenticationOutcome.rejected) {
      return;
    }
    final active = _activeAuthenticationAttempt;
    if (state is AuthenticationInProgress &&
        active != null &&
        sameNormalizedAddressValue(active.principalJid, failure.accountJid)) {
      active.reject(active.mailFailure(AuthMessageKey.emailAuthFailed));
      return;
    }
    await _endAuthenticationSession(
      reason: _AuthenticationSessionEndReason.emailAuthenticationFailure,
      expectedJid: failure.accountJid,
      expectedGeneration: _emailReconnectGeneration,
      failureMessage: const AuthKeyMessage(AuthMessageKey.emailAuthFailed),
    );
  }

  Future<void> _handleXmppAuthenticationFailure(String failedJid) async {
    final active = _activeAuthenticationAttempt;
    if (state is AuthenticationInProgress &&
        active != null &&
        sameNormalizedAddressValue(active.principalJid, failedJid)) {
      active.reject(const AuthKeyMessage(AuthMessageKey.invalidCredentials));
      return;
    }
    await _endAuthenticationSession(
      reason: _AuthenticationSessionEndReason.xmppAuthenticationFailure,
      expectedJid: failedJid,
      failureMessage: const AuthKeyMessage(AuthMessageKey.invalidCredentials),
    );
  }

  Future<void> signup({
    required String username,
    required String password,
    required String confirmPassword,
    required String captchaID,
    required String captcha,
    required bool rememberMe,
    required String welcomeTitle,
    required String welcomeBody,
    EndpointConfig? endpointConfigOverride,
    AvatarUploadPayload? avatar,
  }) async {
    if (state is AuthenticationInProgress) return;
    await _runAuthenticationAttempt(
      (attempt) => _signup(
        attempt: attempt,
        endpointConfigOverride: endpointConfigOverride,
        username: username,
        password: password,
        confirmPassword: confirmPassword,
        captchaID: captchaID,
        captcha: captcha,
        rememberMe: rememberMe,
        welcomeTitle: welcomeTitle,
        welcomeBody: welcomeBody,
        avatar: avatar,
      ),
      backgroundOnly: false,
    );
  }

  Future<void> _signup({
    required _AuthenticationAttempt attempt,
    required String username,
    required String password,
    required String confirmPassword,
    required String captchaID,
    required String captcha,
    required bool rememberMe,
    required String welcomeTitle,
    required String welcomeBody,
    EndpointConfig? endpointConfigOverride,
    AvatarUploadPayload? avatar,
  }) async {
    if (!_credentialStorageAvailable) {
      return;
    }
    if (kEnableDemoChats) {
      await _loginToDemoMode(attempt);
      return;
    }
    if (state is AuthenticationInProgress) {
      _log.fine('Ignoring signup request while authentication is running.');
      return;
    }
    if (_requiredCleanup case final pending?) {
      _emit(AuthenticationFailure(pending));
      return;
    }
    final config = endpointConfigOverride ?? endpointConfig;
    if (!signupUsernameIsValid(username)) {
      _emitSubmissionFailure(
        const AuthKeyMessage(AuthMessageKey.invalidSignupUsername),
        config: config,
        fromSignup: true,
      );
      return;
    }
    final missingMailboxPassword =
        config.smtpEnabled && mailboxPasswordIsBlank(password);
    if (missingMailboxPassword || !newPasswordIsValid(password)) {
      _emitSubmissionFailure(
        AuthKeyMessage(
          missingMailboxPassword || password.isEmpty
              ? AuthMessageKey.passwordRequired
              : AuthMessageKey.passwordTooLong,
        ),
        config: config,
        fromSignup: true,
      );
      return;
    }
    if (password != confirmPassword) {
      _emitSubmissionFailure(
        const AuthKeyMessage(AuthMessageKey.passwordMismatch),
        config: config,
        fromSignup: true,
      );
      return;
    }
    try {
      config.validateForSubmission();
    } on FormatException {
      _emitSubmissionFailure(
        const AuthKeyMessage(AuthMessageKey.invalidEndpoint),
        config: config,
        fromSignup: true,
      );
      return;
    }
    if (config.requiresCustomSignupEndpoint) {
      _emitSubmissionFailure(
        const AuthKeyMessage(AuthMessageKey.signupCustomEndpointRequired),
        config: config,
        fromSignup: true,
      );
      return;
    }
    if (config.smtpEnabled && _availableEmailService == null) {
      _emitSubmissionFailure(
        const AuthKeyMessage(AuthMessageKey.emailSetupFailed),
        config: config,
        fromSignup: true,
      );
      return;
    }
    if (state.allowsAuthenticatedOperations) {
      await _endAuthenticationSession(
        reason: _AuthenticationSessionEndReason.automaticLogout,
        expectedJid: _xmppService.myJid,
      );
      if (state.allowsAuthenticatedOperations ||
          state is AuthenticationSessionEnding) {
        return;
      }
    }
    _log.info(
      'Signup requested '
      '(xmppEnabled: ${config.xmppEnabled}, '
      'smtpEnabled: ${config.smtpEnabled})',
    );
    _emit(const AuthenticationSignUpInProgress(), config: config);
    await _activateEmailFor(config);
    attempt.throwIfCancelled();
    _configureEndpointDependencies(config);
    final host = config.domain;
    final jid = '$username@$host';
    attempt.bindPrincipal(jid);
    for (final key in [_deletionKey(jid), _databaseCleanupKey(jid)]) {
      final pending = await _credentialStore.readResult(key: key);
      if (pending is CredentialReadAbsent) continue;
      _emitSubmissionFailure(
        pending is CredentialReadFailure
            ? const AuthKeyMessage(AuthMessageKey.credentialStorageUnavailable)
            : _deletionFailureFor(jid),
        config: config,
        fromSignup: true,
      );
      return;
    }
    if (!await _ensureSignupMigration() && config.smtpEnabled) {
      _emitSubmissionFailure(
        const AuthKeyMessage(AuthMessageKey.credentialStorageUnavailable),
        config: config,
        fromSignup: true,
      );
      return;
    }
    final key = _signupVerificationKey(jid);
    final previous = await _credentialStore.readResult(key: key);
    final servers = config.smtpEnabled ? _accountServers(config) : null;
    if (servers != null &&
        previous is CredentialReadAbsent &&
        sameNormalizedAddressValue(await rememberedPrincipal(), jid)) {
      _emitSubmissionFailure(
        const AuthKeyMessage(AuthMessageKey.accountAlreadyExists),
        config: config,
        fromSignup: true,
      );
      return;
    }
    const contactAdmin = AuthKeyMessage(AuthMessageKey.signupContactAdmin);
    if (previous is CredentialReadValue &&
        previous.value != _legacySignup &&
        previous.value != servers) {
      _emit(const AuthenticationSignupFailure(contactAdmin), config: config);
      return;
    }
    final changesMarker =
        servers != null &&
        (previous is! CredentialReadValue || previous.value != servers);
    if (previous is CredentialReadFailure ||
        changesMarker && !await _storeAndConfirm(key, servers)) {
      _emitSubmissionFailure(
        const AuthKeyMessage(AuthMessageKey.credentialStorageUnavailable),
        config: config,
        fromSignup: true,
      );
      return;
    }
    AuthenticationState? terminalState;
    provisioning.EmailProvisioningCredentials? emailProvisioningCredentials;
    attempt.throwIfCancelled();
    try {
      const captchaIdKey = 'id';
      const captchaKeyKey = 'key';
      const registerKey = 'register';
      const registerValue = 'Register';
      final response = await _httpClient
          .post(
            _buildRegistrationUrl(config),
            body: {
              _registerBodyKeyUsername: username,
              _registerBodyKeyHost: host,
              _registerBodyKeyPassword: password,
              _registerBodyKeyPassword2: confirmPassword,
              captchaIdKey: captchaID,
              captchaKeyKey: captcha,
              registerKey: registerValue,
            },
          )
          .timeout(_authRequestTimeout);
      if (response.statusCode != 200 && response.statusCode != 201) {
        final rejected = _registrationRejected(response.statusCode);
        if (rejected && changesMarker) {
          final restored = previous is CredentialReadValue
              ? await _storeAndConfirm(key, previous.value)
              : await _deleteAndConfirm(key);
          if (!restored) {
            _emitSubmissionFailure(
              const AuthKeyMessage(AuthMessageKey.credentialStorageUnavailable),
              config: config,
              fromSignup: true,
            );
            return;
          }
        }
        _emit(
          AuthenticationSignupFailure(
            config.smtpEnabled && !rejected
                ? contactAdmin
                : _signupFailureMessageForResponse(response),
          ),
          config: config,
        );
        return;
      }
      if (config.smtpEnabled) {
        Future<bool> undoRegistration() => _undoXmppRegistration(
          username: username,
          config: config,
          password: password,
        );

        if (attempt.cancelled.isCompleted) {
          await undoRegistration();
          throw const BackgroundRestoreCancelled();
        }
        try {
          emailProvisioningCredentials = await _provisioningClientFor(
            config,
          ).createAccount(localpart: username, password: password);
        } on provisioning.EmailProvisioningApiException catch (error) {
          _emit(
            AuthenticationSignupFailure(
              _mailboxRegistrationRejected(error) && await undoRegistration()
                  ? _signupFailureMessageForProvisioningError(error)
                  : contactAdmin,
            ),
            config: config,
          );
          return;
        }
        if (!sameNormalizedAddressValue(
          emailProvisioningCredentials.email,
          jid,
        )) {
          _emit(
            const AuthenticationSignupFailure(contactAdmin),
            config: config,
          );
          return;
        }
        if (!await _credentialStore.delete(key: key)) {
          _emitSubmissionFailure(
            const AuthKeyMessage(AuthMessageKey.credentialStorageUnavailable),
            config: config,
            fromSignup: true,
          );
          return;
        }
      }
      attempt.throwIfCancelled();
      terminalState = await _performLogin(
        attempt: attempt,
        username: username,
        password: password,
        rememberMe: rememberMe,
        requireEmailProvisioned: true,
        emailCredentials: emailProvisioningCredentials,
        pendingAvatar: avatar,
        signupWelcomeTitle: welcomeTitle,
        signupWelcomeBody: welcomeBody,
        endpointConfigOverride: config,
      );
      if (terminalState case AuthenticationFailure(:final message)) {
        terminalState = AuthenticationSignupFailure(message);
      }
      terminalState ??= const AuthenticationSignupFailure(
        AuthKeyMessage(AuthMessageKey.signupFailedTryAgain),
      );
    } on BackgroundRestoreCancelled {
      rethrow;
    } on Exception catch (error, stackTrace) {
      _log.warning('Signup failed', error, stackTrace);
      terminalState = AuthenticationSignupFailure(
        config.smtpEnabled && emailProvisioningCredentials == null
            ? contactAdmin
            : AuthKeyMessage(
                _looksLikeConnectivityError(error)
                    ? AuthMessageKey.connectionUnavailable
                    : AuthMessageKey.signupFailedTryAgain,
              ),
      );
    }
    if (terminalState is AuthenticationComplete) attempt.throwIfCancelled();
    _emit(terminalState, config: config);
    if (terminalState is AuthenticationComplete) {
      unawaited(_triggerEmailReconnect());
    }
  }

  Future<PasswordBreachCheckResult> checkPasswordBreach({
    required String password,
  }) async {
    if (!newPasswordIsValid(password)) {
      return PasswordBreachCheckResult.unavailable;
    }
    final hash = sha1.convert(utf8.encode(password)).toString().toUpperCase();
    final subhash = hash.substring(0, 5);
    try {
      final response = await _httpClient
          .get(Uri.parse('https://api.pwnedpasswords.com/range/$subhash'))
          .timeout(_authRequestTimeout);
      if (response.statusCode != 200) {
        return PasswordBreachCheckResult.unavailable;
      }
      final isBreached = response.body.split('\r\n').any((entry) {
        final pwned = '$subhash${entry.split(':')[0]}';
        return pwned == hash;
      });
      if (isBreached) {
        return PasswordBreachCheckResult.breached;
      }
      return PasswordBreachCheckResult.safe;
    } on Exception catch (_) {
      return PasswordBreachCheckResult.unavailable;
    }
  }

  Future<String> fetchCaptchaHtml({EndpointConfig? config}) async {
    final resolvedConfig = config ?? endpointConfig;
    if (resolvedConfig.requiresCustomSignupEndpoint) {
      return '';
    }
    try {
      const okStatus = 200;
      final response = await _httpClient
          .get(_buildRegistrationUrl(resolvedConfig))
          .timeout(_authRequestTimeout);
      if (response.statusCode != okStatus) return '';
      return response.body;
    } on Exception catch (_) {
      return '';
    }
  }

  Future<String> fetchCaptchaSrc({EndpointConfig? config}) async {
    final resolvedConfig = config ?? endpointConfig;
    final captchaHtml = await fetchCaptchaHtml(config: resolvedConfig);
    if (captchaHtml.isEmpty) {
      return '';
    }
    try {
      final document = XmlDocument.parse(captchaHtml);
      final image = document.findAllElements('img').firstOrNull;
      return _normalizeCaptchaSrc(
        image?.getAttribute('src') ?? '',
        resolvedConfig,
      );
    } on Exception catch (_) {
      return '';
    }
  }

  String _normalizeCaptchaSrc(String src, EndpointConfig config) {
    final trimmed = src.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    final host = config.domain.trim();
    final effectiveHost = host.isEmpty ? EndpointConfig.defaultDomain : host;
    final hostSubstituted = trimmed.replaceAll('@HOST@', effectiveHost);
    final parsed = Uri.tryParse(hostSubstituted);
    if (parsed == null) {
      return hostSubstituted;
    }
    if (parsed.hasScheme) {
      return parsed.toString();
    }
    return _buildBaseUrl(config).resolveUri(parsed).toString();
  }

  Future<String> fetchCaptchaSrcWithRetry({EndpointConfig? config}) async {
    final resolvedConfig = config ?? endpointConfig;
    if (resolvedConfig.requiresCustomSignupEndpoint) {
      return '';
    }
    const retryDelay = Duration(seconds: 1);
    const maxAttempts = 3;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      final src = await fetchCaptchaSrc(config: resolvedConfig);
      if (src.trim().isNotEmpty) {
        return src;
      }
      if (attempt < maxAttempts - 1) {
        await Future<void>.delayed(retryDelay);
      }
    }
    return '';
  }

  Future<void> logout({LogoutSeverity severity = LogoutSeverity.auto}) async {
    if (state is AuthenticationExplicitLogoutInProgress ||
        state is AuthenticationSessionEnding ||
        state is! AuthenticationComplete) {
      return;
    }
    if (severity == LogoutSeverity.normal && _passwordWasSkipped) {
      _log.warning('Normal logout blocked for device-only password account.');
      return;
    }
    final expectedJid = _xmppService.myJid;
    await _endAuthenticationSession(
      reason: severity.isNormal
          ? _AuthenticationSessionEndReason.explicitLogout
          : _AuthenticationSessionEndReason.automaticLogout,
      expectedJid: expectedJid,
    );
  }

  Future<void> _endAuthenticationSession({
    required _AuthenticationSessionEndReason reason,
    required String? expectedJid,
    int? expectedGeneration,
    AuthMessage? failureMessage,
  }) async {
    assert(reason.isFailure == (failureMessage != null));
    bool changingAccount(AuthenticationState current) =>
        current is AuthenticationPasswordChangeInProgress ||
        current is AuthenticationUnregisterInProgress;

    while (true) {
      if (changingAccount(state)) {
        await stream.firstWhere((current) => !changingAccount(current));
        continue;
      }
      if (!reason.isFailure || expectedJid == null) {
        break;
      }
      final beforeRead = state;
      final pending = await _credentialStore.readResult(
        key: _deletionKey(expectedJid),
      );
      if (!identical(beforeRead, state)) continue;
      if (pending is CredentialReadAbsent) break;
      if (pending is CredentialReadValue ||
          beforeRead is AuthenticationUnregisterFailure &&
              beforeRead.requiresAdministrator) {
        if (reason ==
            _AuthenticationSessionEndReason.emailAuthenticationFailure) {
          return;
        }
        failureMessage = _deletionFailureFor(expectedJid);
      } else {
        failureMessage = const AuthKeyMessage(
          AuthMessageKey.credentialStorageUnavailable,
        );
      }
      break;
    }
    if (expectedGeneration != null &&
        expectedGeneration != _emailReconnectGeneration) {
      return;
    }
    final stateSnapshot = state;
    if (stateSnapshot is AuthenticationExplicitLogoutInProgress ||
        stateSnapshot is AuthenticationSessionEnding ||
        stateSnapshot is! AuthenticationComplete) {
      return;
    }
    if (expectedJid != null &&
        !sameNormalizedAddressValue(_xmppService.myJid, expectedJid)) {
      return;
    }
    final active = _activeAuthenticationAttempt;
    if (active != null && active.principalJid == expectedJid) active.cancel();
    _emit(
      reason == _AuthenticationSessionEndReason.explicitLogout
          ? AuthenticationExplicitLogoutInProgress(
              config: stateSnapshot.config,
              sessionAccess: stateSnapshot.sessionAccess,
              savedLoginAvailability: stateSnapshot.savedLoginAvailability,
            )
          : AuthenticationSessionEnding(config: stateSnapshot.config),
    );
    if (reason == _AuthenticationSessionEndReason.explicitLogout) {
      unawaited(_persistPendingLogoutBarrierBestEffort());
    }
    final runtimeOwnershipReleased = await _shutdownAuthenticationSession(
      reason: reason,
      expectedJid: expectedJid,
    );
    if (!runtimeOwnershipReleased) {
      _log.severe(
        'Authentication session cleanup did not release runtime ownership; '
        'terminating the process.',
      );
      _terminateProcess();
      return;
    }
    if (reason.isFailure) {
      if (state is AuthenticationSessionEnding) {
        _emit(AuthenticationSessionFailure(failureMessage!));
      }
    } else if (state is AuthenticationSessionEnding ||
        state is AuthenticationExplicitLogoutInProgress) {
      _emit(const AuthenticationNone());
    }
  }

  Future<bool> _shutdownAuthenticationSession({
    required _AuthenticationSessionEndReason reason,
    required String? expectedJid,
  }) async {
    _invalidateEmailReconnectGeneration();
    final explicitLogoutServiceShutdownFuture =
        reason.severity == LogoutSeverity.normal
        ? _shutdownExplicitLogoutServices(jid: expectedJid)
        : null;
    final cleanupFuture =
        _finishAuthenticationSessionShutdown(
          reason: reason,
          expectedJid: expectedJid,
          explicitLogoutServiceShutdownFuture:
              explicitLogoutServiceShutdownFuture,
        ).timeout(
          _logoutCleanupTimeout,
          onTimeout: () {
            _log.severe(
              'Authentication session cleanup exceeded '
              '${_logoutCleanupTimeout.inSeconds} seconds.',
            );
            return false;
          },
        );
    if (reason.severity != LogoutSeverity.normal) {
      return cleanupFuture;
    }
    var cleanupReturned = false;
    try {
      final runtimeOwnershipReleased = await cleanupFuture;
      cleanupReturned = true;
      return runtimeOwnershipReleased;
    } finally {
      if (!cleanupReturned) {
        _log.severe(
          'Authentication session cleanup failed during explicit logout; '
          'terminating the process.',
        );
        _terminateProcess();
      }
    }
  }

  Future<bool> _finishAuthenticationSessionShutdown({
    required _AuthenticationSessionEndReason reason,
    required String? expectedJid,
    Future<({bool durableCleanupSucceeded, bool runtimeOwnershipReleased})>?
    explicitLogoutServiceShutdownFuture,
  }) async {
    final severity = reason.severity;
    final logoutJid = expectedJid;
    final notificationsCleared =
        logoutJid == null ||
            reason == _AuthenticationSessionEndReason.lifecycleShutdown
        ? null
        : _clearAccountNotifications(logoutJid);
    var runtimeOwnershipReleased = true;
    var durableCleanupSucceeded = true;
    try {
      if (reason.isFailure) {
        await _suppressStoredAutologin();
      }
      if (severity == LogoutSeverity.normal) {
        final explicitLogoutServiceShutdown =
            await explicitLogoutServiceShutdownFuture!;
        if (!explicitLogoutServiceShutdown.durableCleanupSucceeded) {
          durableCleanupSucceeded = false;
        }
        if (!explicitLogoutServiceShutdown.runtimeOwnershipReleased) {
          runtimeOwnershipReleased = false;
        }
      } else if (endpointConfig.smtpEnabled) {
        try {
          final emailDurableCleanupSucceeded = await _runLoggedLogoutStep(
            'email shutdown',
            () async =>
                await _emailService?.shutdownForLogout(
                  jid: logoutJid,
                  clearCredentials: false,
                ) ??
                true,
          );
          if (!emailDurableCleanupSucceeded) {
            durableCleanupSucceeded = false;
          }
        } on EmailServiceException catch (error, stackTrace) {
          runtimeOwnershipReleased = false;
          _log.warning(
            'Failed to shut down email during logout.',
            error,
            stackTrace,
          );
        }
      }
    } finally {
      try {
        await _runLoggedLogoutStep(
          'linked XMPP account shutdown',
          () async => await _linkedXmppAccountService?.deactivate(),
        );
      } on Exception catch (error, stackTrace) {
        runtimeOwnershipReleased = false;
        _log.warning(
          'Failed to shut down linked XMPP accounts during logout.',
          error,
          stackTrace,
        );
      }
      try {
        await _runLoggedLogoutStep('xmpp disconnect', _xmppService.disconnect);
      } on Exception catch (error, stackTrace) {
        runtimeOwnershipReleased = false;
        _log.warning(
          'Failed to disconnect XMPP during logout.',
          error,
          stackTrace,
        );
      }
      if (severity == LogoutSeverity.normal) {
        try {
          final foregroundStopped = await _runLoggedLogoutStep(
            'foreground service stop',
            () async {
              final controller = _foregroundRuntimeController;
              if (controller == null) {
                return true;
              }
              return controller.forceStopAfterExplicitSessionEnd();
            },
          );
          if (!foregroundStopped) {
            runtimeOwnershipReleased = false;
          }
        } on Exception catch (error, stackTrace) {
          runtimeOwnershipReleased = false;
          _log.warning(
            'Failed to stop foreground runtime ownership.',
            error,
            stackTrace,
          );
        }
      } else {
        try {
          await _markForegroundInactiveIfStopped();
        } on Exception catch (error, stackTrace) {
          runtimeOwnershipReleased = false;
          _log.warning(
            'Failed to refresh foreground runtime ownership.',
            error,
            stackTrace,
          );
        }
      }
    }

    if (await notificationsCleared == false) durableCleanupSucceeded = false;
    if (severity == LogoutSeverity.normal) {
      try {
        final storedLoginCredentialsCleared = await _runLoggedLogoutStep(
          'clear stored login credentials',
          _clearStoredAutologinCredentials,
        );
        if (!storedLoginCredentialsCleared) {
          durableCleanupSucceeded = false;
        }
      } on Exception catch (error, stackTrace) {
        durableCleanupSucceeded = false;
        _log.warning(
          'Failed to clear stored login credentials.',
          error,
          stackTrace,
        );
      }
      if (!durableCleanupSucceeded) {
        _log.warning('Leaving logout barrier in place.');
      }
    }

    _emailService?.clearSessionCredentials();
    return runtimeOwnershipReleased;
  }

  Future<void> _markForegroundInactiveIfStopped() async {
    await _foregroundRuntimeController?.refreshAfterSessionEnd();
  }

  ({String jid, String record})? _unrecordedCleanup;
  ({String jid, Future<bool>? operation})? _deletionShutdown;

  AuthLocalCleanup? get _requiredCleanup {
    if (_unrecordedCleanup case final pending?) {
      return AuthLocalCleanup(pending.jid);
    }
    if (_deletionShutdown case final pending?) {
      return AuthLocalCleanup(
        pending.jid,
        waitingForShutdown: pending.operation != null,
      );
    }
    return null;
  }

  Future<bool> _releaseDeletedAccount(String jid) async {
    final pending = _deletionShutdown;
    if (pending != null && (pending.jid != jid || pending.operation != null)) {
      return false;
    }
    final operation = _stopDeletedAccount(jid, retireLinked: pending == null);
    _deletionShutdown = (jid: jid, operation: operation);
    return operation
        .then((stopped) {
          _deletionShutdown = stopped ? null : (jid: jid, operation: null);
          return stopped;
        })
        .timeout(_logoutCleanupTimeout, onTimeout: () => false);
  }

  Future<bool> _stopDeletedAccount(
    String jid, {
    required bool retireLinked,
  }) async {
    final principal = _xmppService.myJid;
    if (principal != null && !sameNormalizedAddressValue(principal, jid)) {
      return false;
    }
    _hostedAccountService?.deactivate();
    _invalidateEmailReconnectGeneration();
    final linked = await _runAccountLocalCleanupStep(
      'linked accounts',
      () async {
        try {
          if (retireLinked) {
            await _linkedXmppAccountService?.deletePrincipalAccountCredentials(
              jid,
            );
          }
        } finally {
          await _linkedXmppAccountService?.deactivate();
        }
      },
    );
    final stopped = await _runAccountLocalCleanupStep(
      'session shutdown',
      () async {
        final result = principal == null
            ? await _shutdownEmailForLogout(jid: jid, clearCredentials: false)
            : await _shutdownExplicitLogoutServices(jid: jid, deleting: true);
        return result.durableCleanupSucceeded &&
            result.runtimeOwnershipReleased;
      },
    );
    final disconnected =
        principal == null && !_xmppService.needsReset ||
        await _runAccountLocalCleanupStep(
          'disconnect',
          _xmppService.disconnect,
        );
    final foreground = await _runAccountLocalCleanupStep(
      'foreground runtime',
      () async =>
          _foregroundRuntimeController?.forceStopAfterExplicitSessionEnd(),
    );
    return linked && stopped && disconnected && foreground;
  }

  Future<bool> _runAccountLocalCleanupStep<T>(
    String step,
    Future<T> Function() run,
  ) async {
    try {
      final result = await run();
      return result != false;
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Failed to complete account local data cleanup step: $step.',
        error,
        stackTrace,
      );
      return false;
    }
  }

  Future<String?> _prepareCleanup(String jid) async {
    final stored = await _readDatabaseSecrets(jid, failOnReadError: true);
    final prefixes = {
      ?stored.prefix,
      ?await _readPartialUnregisterDatabasePrefix(jid),
      ?_validatedDatabasePrefix(
        _xmppService.activeDatabasePrefix,
        logContext: 'preparing unregister cleanup',
      ),
    };
    return prefixes.singleOrNull;
  }

  Future<void> retryLocalCleanup() async {
    if (state case AuthenticationFailure(
      message: final AuthLocalCleanup cleanup,
    )) {
      await _runAuthenticationAttempt((attempt) async {
        _emit(
          const AuthenticationLogInInProgress(
            cancellation: LoginCancellation.unavailable,
          ),
        );
        final jid = cleanup.jid;
        final key = _databaseCleanupKey(jid);
        final complete = await _runAccountLocalCleanupStep(
          'retry local cleanup',
          () async {
            if (_unrecordedCleanup case final pending?) {
              if (pending.jid != jid ||
                  !await _storeAndConfirm(key, pending.record)) {
                return false;
              }
              _unrecordedCleanup = null;
            }
            if (_deletionShutdown != null &&
                !await _releaseDeletedAccount(jid)) {
              return false;
            }
            return switch (await _credentialStore.readResult(key: key)) {
              CredentialReadValue(:final value) => await _finishLocalCleanup(
                jid,
                value,
              ),
              CredentialReadAbsent() => true,
              CredentialReadFailure() => false,
            };
          },
        );
        _emit(
          complete
              ? const AuthenticationNone()
              : AuthenticationFailure(
                  _requiredCleanup ?? AuthLocalCleanup(jid),
                ),
        );
      }, backgroundOnly: false);
    }
  }

  String? _validatedDatabasePrefix(
    String? databasePrefix, {
    required String logContext,
  }) {
    final trimmed = databasePrefix?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    final normalized = tryNormalizeAppOwnedPathSegment(trimmed);
    if (normalized == null) {
      _log.warning('Ignoring invalid database prefix while $logContext.');
      return null;
    }
    return normalized;
  }

  Future<bool> changePassword({
    required String username,
    required String host,
    required String oldPassword,
    required String password,
    required String password2,
  }) async {
    if (!state.allowsAuthenticatedOperations ||
        state is AuthenticationPasswordChangeInProgress ||
        state is AuthenticationUnregisterInProgress) {
      return false;
    }
    if (!newPasswordIsValid(password)) {
      _emit(
        AuthenticationPasswordChangeFailure(
          AuthKeyMessage(
            password.isEmpty
                ? AuthMessageKey.passwordRequired
                : AuthMessageKey.passwordTooLong,
          ),
          sessionAccess: _currentSessionAccess,
          savedLoginAvailability: _currentSavedLoginAvailability,
        ),
      );
      return false;
    }
    if (password != password2) {
      _emit(
        AuthenticationPasswordChangeFailure(
          AuthKeyMessage(AuthMessageKey.passwordMismatch),
          sessionAccess: _currentSessionAccess,
          savedLoginAvailability: _currentSavedLoginAvailability,
        ),
      );
      return false;
    }
    _emit(
      AuthenticationPasswordChangeInProgress(
        sessionAccess: _currentSessionAccess,
        savedLoginAvailability: _currentSavedLoginAvailability,
      ),
    );
    final normalizedUsername = username.trim();
    final configuredHost = endpointConfig.domain.trim();
    final accountJid = normalizedAddressValue(
      validatedAccountAddress('$normalizedUsername@$configuredHost'),
    );
    if (accountJid == null ||
        host.trim().toLowerCase() != configuredHost.toLowerCase() ||
        !sameNormalizedAddressValue(_xmppService.myJid, accountJid)) {
      _emit(
        AuthenticationPasswordChangeFailure(
          AuthKeyMessage(AuthMessageKey.passwordChangeFailed),
          sessionAccess: _currentSessionAccess,
          savedLoginAvailability: _currentSavedLoginAvailability,
        ),
      );
      return false;
    }
    var effectiveOldPassword = oldPassword;
    if (passwordWasSkipped) {
      final resolvedPassword = await _resolveDeviceOnlyPassword(
        jid: accountJid,
      );
      if (resolvedPassword == null) {
        _emit(
          AuthenticationPasswordChangeFailure(
            AuthKeyMessage(AuthMessageKey.deviceOnlyPasswordUnavailable),
            sessionAccess: _currentSessionAccess,
            savedLoginAvailability: _currentSavedLoginAvailability,
          ),
        );
        return false;
      }
      effectiveOldPassword = resolvedPassword;
    }
    if (!endpointConfig.smtpEnabled) {
      return _submitPasswordChange(
        username: normalizedUsername,
        host: configuredHost,
        jid: accountJid,
        oldPassword: effectiveOldPassword,
        password: password,
        password2: password2,
      );
    }
    final email = _emailService;
    var failure = AuthMessageKey.passwordChangeEmailNotReady;
    try {
      final result = await email?.runPasswordChangeWhenReady(
        jid: accountJid,
        password: password,
        submit: (refreshEmailPassword) {
          if (state is! AuthenticationPasswordChangeInProgress ||
              !identical(_emailService, email)) {
            return Future.value(null);
          }
          return _submitPasswordChange(
            username: normalizedUsername,
            host: configuredHost,
            jid: accountJid,
            oldPassword: effectiveOldPassword,
            password: password,
            password2: password2,
            refreshEmailPassword: refreshEmailPassword,
          );
        },
      );
      if (result != null) return result;
    } on EmailServiceStoppingException {
      failure = AuthMessageKey.passwordChangeEmailRecoveryRequired;
    }
    if (state is AuthenticationPasswordChangeInProgress) {
      _emit(
        AuthenticationPasswordChangeFailure(
          AuthKeyMessage(failure),
          sessionAccess: _currentSessionAccess,
          savedLoginAvailability: _currentSavedLoginAvailability,
        ),
      );
    }
    return false;
  }

  Future<bool> _submitPasswordChange({
    required String username,
    required String host,
    required String jid,
    required String oldPassword,
    required String password,
    required String password2,
    Future<EmailPasswordRefreshResult> Function(bool persistCredentials)?
    refreshEmailPassword,
  }) async {
    if (EndpointConfig(domain: host).isAxiImDomain) {
      final hostedError = await _changeHostedAccountPassword(
        email: jid,
        oldPassword: oldPassword,
        newPassword: password,
      );
      if (hostedError != null) {
        _emit(
          AuthenticationPasswordChangeFailure(
            hostedError,
            sessionAccess: _currentSessionAccess,
            savedLoginAvailability: _currentSavedLoginAvailability,
          ),
        );
        return false;
      }
      _hostedAccountService?.accountPasswordChanged(jid);
      final refreshResult = await _updateStoredPasswords(
        jid: jid,
        newPassword: password,
        refreshEmailPassword: refreshEmailPassword,
      );
      if (_hostedAccountService?.snapshot.accountJid ==
              HostedAccountService.normalizedAccountJid(jid) &&
          sameBareAddress(_xmppService.myJid, jid)) {
        unawaited(_hostedAccountService?.refresh(accountJid: jid));
      }
      await _clearSkippedPasswordSecrets();
      _emit(
        AuthenticationPasswordChangeSuccess(
          _passwordChangeSuccessMessage(refreshResult),
          sessionAccess: _currentSessionAccess,
          savedLoginAvailability: _currentSavedLoginAvailability,
        ),
      );
      return true;
    }
    final shouldChangeXmppPassword = endpointConfig.xmppEnabled;
    final shouldChangeEmailPassword = endpointConfig.smtpEnabled;
    final emailAddress = shouldChangeEmailPassword
        ? await _resolveEmailAddress(username: username, host: host)
        : null;
    try {
      if (!shouldChangeXmppPassword) {
        if (!shouldChangeEmailPassword || emailAddress == null) {
          _emit(
            AuthenticationPasswordChangeFailure(
              AuthKeyMessage(AuthMessageKey.passwordChangeDisabled),
              sessionAccess: _currentSessionAccess,
              savedLoginAvailability: _currentSavedLoginAvailability,
            ),
          );
          return false;
        }
        final emailError = await _changeProvisionedEmailPassword(
          email: emailAddress,
          oldPassword: oldPassword,
          newPassword: password,
        );
        if (emailError != null) {
          _emit(
            AuthenticationPasswordChangeFailure(
              emailError,
              sessionAccess: _currentSessionAccess,
              savedLoginAvailability: _currentSavedLoginAvailability,
            ),
          );
          return false;
        }
        final refreshResult = await _updateStoredPasswords(
          jid: jid,
          newPassword: password,
          refreshEmailPassword: refreshEmailPassword,
        );
        await _clearSkippedPasswordSecrets();
        _emit(
          AuthenticationPasswordChangeSuccess(
            _passwordChangeSuccessMessage(refreshResult),
            sessionAccess: _currentSessionAccess,
            savedLoginAvailability: _currentSavedLoginAvailability,
          ),
        );
        return true;
      }

      final response = await _postRegisterForm(
        primary: _buildChangePasswordUrl(),
        fallback: _buildChangePasswordLegacyUrl(),
        body: {
          _registerBodyKeyUsername: username,
          _registerBodyKeyHost: host,
          _registerBodyKeyPassword: password,
          _registerBodyKeyPassword2: password2,
          _registerBodyKeyPasswordOld: oldPassword,
          _registerBodyKeyPasswordOldLegacy: oldPassword,
        },
      );
      if (response.statusCode == 200) {
        if (shouldChangeEmailPassword && emailAddress != null) {
          final emailError = await _changeProvisionedEmailPassword(
            email: emailAddress,
            oldPassword: oldPassword,
            newPassword: password,
          );
          if (emailError != null) {
            final rollbackSucceeded = await _attemptXmppPasswordRollback(
              username: username,
              host: host,
              oldPassword: oldPassword,
              newPassword: password,
            );
            _log.warning(
              'Email password change failed; xmpp rollback '
              '${rollbackSucceeded ? 'succeeded' : 'failed'}.',
            );
            _emit(
              AuthenticationPasswordChangeFailure(
                emailError,
                sessionAccess: _currentSessionAccess,
                savedLoginAvailability: _currentSavedLoginAvailability,
              ),
            );
            return false;
          }
        }
        final refreshResult = await _updateStoredPasswords(
          jid: jid,
          newPassword: password,
          refreshEmailPassword: refreshEmailPassword,
        );
        await _clearSkippedPasswordSecrets();
        _emit(
          AuthenticationPasswordChangeSuccess(
            _passwordChangeSuccessMessage(refreshResult),
            sessionAccess: _currentSessionAccess,
            savedLoginAvailability: _currentSavedLoginAvailability,
          ),
        );
        return true;
      }
      _emit(
        AuthenticationPasswordChangeFailure(
          _passwordChangeFailureMessageForResponse(response),
          sessionAccess: _currentSessionAccess,
          savedLoginAvailability: _currentSavedLoginAvailability,
        ),
      );
      _log.warning('Password change failed (${response.statusCode}).');
    } on Exception catch (error, stackTrace) {
      _log.warning('Password change failed', error, stackTrace);
      _emit(
        AuthenticationPasswordChangeFailure(
          AuthKeyMessage(
            _looksLikeConnectivityError(error)
                ? AuthMessageKey.connectionUnavailable
                : AuthMessageKey.passwordChangeFailed,
          ),
          sessionAccess: _currentSessionAccess,
          savedLoginAvailability: _currentSavedLoginAvailability,
        ),
      );
    }
    return false;
  }

  Future<AuthMessage?> _changeProvisionedEmailPassword({
    required String email,
    required String oldPassword,
    required String newPassword,
  }) async {
    try {
      await _emailProvisioningClient.changePassword(
        email: email,
        oldPassword: oldPassword,
        newPassword: newPassword,
      );
      return null;
    } on provisioning.EmailProvisioningApiException catch (error, stackTrace) {
      _log.warning('Email password change failed', error, stackTrace);
      if (error is provisioning.EmailProvisioningApiNotFoundException) {
        return const AuthKeyMessage(AuthMessageKey.accountNotFound);
      }
      if (error
          is provisioning.EmailProvisioningApiAuthenticationFailedException) {
        return const AuthKeyMessage(AuthMessageKey.passwordIncorrect);
      }
      if (_looksLikeConnectivityError(error)) {
        return const AuthKeyMessage(AuthMessageKey.connectionUnavailable);
      }
      if (error is provisioning.EmailProvisioningApiUnavailableException) {
        return const AuthKeyMessage(AuthMessageKey.emailServerUnreachable);
      }
      if (error
          is provisioning.EmailProvisioningApiInvalidConfigurationException) {
        return const AuthKeyMessage(AuthMessageKey.passwordChangeFailed);
      }
      final detail = _userVisibleProvisioningErrorDetail(error.debugMessage);
      if (detail != null) {
        return AuthRawMessage(detail);
      }
      return const AuthKeyMessage(AuthMessageKey.passwordChangeFailed);
    } on Exception catch (error, stackTrace) {
      _log.warning('Email password change failed', error, stackTrace);
      return const AuthKeyMessage(AuthMessageKey.passwordChangeFailed);
    }
  }

  String _idempotencyKeyForHostedPasswordChange(
    _AxiV1PasswordChangeRequest request,
  ) {
    final existingRequest = _hostedPasswordChangeRequest;
    final existingKey = _hostedPasswordChangeIdempotencyKey;
    if (existingRequest == request && existingKey != null) {
      return existingKey;
    }
    final key = const Uuid().v4();
    _hostedPasswordChangeRequest = request;
    _hostedPasswordChangeIdempotencyKey = key;
    return key;
  }

  void _clearHostedPasswordChangeIdempotency() {
    _hostedPasswordChangeRequest = null;
    _hostedPasswordChangeIdempotencyKey = null;
  }

  Future<AuthMessage?> _changeHostedAccountPassword({
    required String email,
    required String oldPassword,
    required String newPassword,
  }) async {
    final request = _AxiV1PasswordChangeRequest(
      email: email,
      oldPassword: oldPassword,
      newPassword: newPassword,
    );
    final idempotencyKey = _idempotencyKeyForHostedPasswordChange(request);
    try {
      await _emailProvisioningClient.changeHostedPassword(
        email: email,
        oldPassword: oldPassword,
        newPassword: newPassword,
        idempotencyKey: idempotencyKey,
      );
      _clearHostedPasswordChangeIdempotency();
      return null;
    } on provisioning.EmailProvisioningApiException catch (error, stackTrace) {
      _log.warning('Hosted password change failed', error, stackTrace);
      if (!error.isRecoverable) {
        _clearHostedPasswordChangeIdempotency();
      }
      return _hostedAccountFailureMessage(
        error,
        fallback: AuthMessageKey.passwordChangeFailed,
      );
    } on Exception catch (error, stackTrace) {
      _log.warning('Hosted password change failed', error, stackTrace);
      _clearHostedPasswordChangeIdempotency();
      return AuthKeyMessage(
        _looksLikeConnectivityError(error)
            ? AuthMessageKey.connectionUnavailable
            : AuthMessageKey.passwordChangeFailed,
      );
    }
  }

  Future<bool> _attemptXmppPasswordRollback({
    required String username,
    required String host,
    required String oldPassword,
    required String newPassword,
  }) async {
    try {
      final response = await _postRegisterForm(
        primary: _buildChangePasswordUrl(),
        fallback: _buildChangePasswordLegacyUrl(),
        body: {
          _registerBodyKeyUsername: username,
          _registerBodyKeyHost: host,
          _registerBodyKeyPassword: oldPassword,
          _registerBodyKeyPassword2: oldPassword,
          _registerBodyKeyPasswordOld: newPassword,
          _registerBodyKeyPasswordOldLegacy: newPassword,
        },
      );
      return response.statusCode == 200;
    } on Exception catch (error, stackTrace) {
      _log.warning('Failed to rollback xmpp password', error, stackTrace);
      return false;
    }
  }

  Future<AuthMessage?> _deleteHostedAccount(_DeleteRequest request) async {
    try {
      await _emailProvisioningClient.deleteHostedAccount(
        email: request.email,
        password: request.password,
        idempotencyKey: request.idempotencyKey,
      );
      return null;
    } on provisioning.EmailProvisioningApiException catch (error, stackTrace) {
      _log.warning('Hosted account deletion failed', error, stackTrace);
      if (error
              is provisioning.EmailProvisioningApiAuthenticationFailedException ||
          error is provisioning.EmailProvisioningApiRejectedException &&
              error.code ==
                  provisioning.EmailProvisioningApiErrorCode.authFailed) {
        return const AuthKeyMessage(AuthMessageKey.passwordIncorrect);
      }
      final detail = _userVisibleProvisioningErrorDetail(error.debugMessage);
      if (error is provisioning.EmailProvisioningApiNotFoundException ||
          detail != null && _detailMentionsNotFound(detail)) {
        return null;
      }
      return _hostedAccountFailureMessage(
        error,
        fallback: AuthMessageKey.accountDeletionFailed,
      );
    } on Exception catch (error, stackTrace) {
      _log.warning('Hosted account deletion failed', error, stackTrace);
      return AuthKeyMessage(
        _looksLikeConnectivityError(error)
            ? AuthMessageKey.connectionUnavailable
            : AuthMessageKey.accountDeletionFailed,
      );
    }
  }

  RegisteredCredentialKey _deletionKey(String jid) =>
      CredentialStore.registerKey('deleted_mailbox_v1_${_normalizeJid(jid)}');

  String _deletionRecord(EndpointConfig config, String prefix) => jsonEncode([
    _accountServers(config),
    prefix,
    if (!config.smtpEnabled) 'xmpp',
  ]);

  AuthKeyMessage _deletionFailureFor(String jid) => AuthKeyMessage(
    isAxiJid(jid)
        ? AuthMessageKey.accountDeletionFailed
        : AuthMessageKey.selfHostedAccountDeletionFailed,
  );

  Future<bool> _emailRecoveryBlocked(String jid) async =>
      await _credentialStore.readResult(key: _deletionKey(jid))
          is! CredentialReadAbsent;

  Future<AuthMessage?> _deleteAccount({
    required EndpointConfig config,
    required String jid,
    required String prefix,
    required _DeleteRequest requestData,
    required String record,
    required bool Function() stillDeletingAccount,
  }) async {
    final failure = _deletionFailureFor(jid);
    const wrongPassword = AuthKeyMessage(AuthMessageKey.passwordIncorrect);
    const localFailure = AuthKeyMessage(AuthMessageKey.accountDeletionFailed);
    final principal = parseJid(jid);
    if (principal == null) return localFailure;
    final key = _deletionKey(jid);
    final saved = await _credentialStore.readResult(key: key);
    if (saved is CredentialReadFailure) return localFailure;
    final scope = _deletionRecord(config, prefix);
    if (saved is CredentialReadValue) {
      final previous = _cleanupRecord(saved.value);
      if (!config.isAxiImDomain ||
          _hostedDelete?.token != requestData.token ||
          previous?.first != scope ||
          previous?.last != requestData.token) {
        return failure;
      }
    }
    final password = requestData.password;
    if (password.isEmpty) return wrongPassword;
    config.validateForSubmission();
    final mail = _availableEmailService;
    if (config.smtpEnabled && mail == null) return localFailure;
    if (!config.isAxiImDomain &&
        !config.smtpEnabled &&
        await (mail == null
            ? EmailService.hasStoredMailbox(_credentialStore, jid, prefix)
            : mail.hasLocalMailbox(jid: jid, databasePrefix: prefix))) {
      return const AuthKeyMessage(AuthMessageKey.enableEmailForDeletion);
    }
    if (!stillDeletingAccount()) return localFailure;
    final guard = jsonEncode([scope, record, requestData.token]);
    if (saved is! CredentialReadValue || saved.value != guard) {
      if (!await _storeAndConfirm(key, guard) || !stillDeletingAccount()) {
        if (saved is CredentialReadAbsent) await _deleteAndConfirm(key);
        return localFailure;
      }
    }
    if (config.isAxiImDomain) {
      final error = await _deleteHostedAccount(requestData);
      if (error == null) {
        _hostedDelete = null;
      } else if (saved is CredentialReadAbsent &&
          (error == wrongPassword ||
              error == const AuthKeyMessage(AuthMessageKey.rateLimited))) {
        _hostedDelete = null;
        if (!await _deleteAndConfirm(key)) return failure;
      } else {
        requestData.passwordRejected = error == wrongPassword;
        _hostedDelete = requestData;
      }
      return error;
    }
    try {
      if (config.smtpEnabled) {
        final abort = Completer<void>();
        try {
          await _emailProvisioningClient
              .deleteSelfHostedMailbox(
                email: requestData.email,
                password: password,
                abortTrigger: abort.future,
              )
              .timeout(
                _authRequestTimeout,
                onTimeout: () {
                  abort.complete();
                  throw TimeoutException('Mailbox deletion');
                },
              );
        } on provisioning.EmailProvisioningApiAuthenticationFailedException {
          return await _deleteAndConfirm(key) ? wrongPassword : failure;
        }
        if (!stillDeletingAccount()) return failure;
      }
      final abort = Completer<void>();
      final request =
          http.AbortableRequest(
              'POST',
              _buildBaseUrl(config).replace(path: '/register/delete/'),
              abortTrigger: abort.future,
            )
            ..followRedirects = false
            ..headers['Accept-Language'] = 'en'
            ..bodyFields = {
              _registerBodyKeyUsername: principal.local,
              _registerBodyKeyHost: config.domain,
              _registerBodyKeyPassword: password,
            };
      final response = await _httpClient
          .send(request)
          .then(http.Response.fromStream)
          .timeout(
            _authRequestTimeout,
            onTimeout: () {
              abort.complete();
              throw TimeoutException('XMPP account deletion');
            },
          );
      if (response.statusCode == 200 &&
          response.body.trim() ==
              'Your XMPP account was successfully unregistered.') {
        return null;
      }
      if (!config.smtpEnabled &&
          (response.statusCode == 401 ||
              _registerErrorDetail(response)?.toLowerCase() ==
                  'incorrect password')) {
        return await _deleteAndConfirm(key) ? wrongPassword : failure;
      }
    } on provisioning.EmailProvisioningApiException {
      return failure;
    } on TimeoutException {
      return failure;
    } on http.ClientException {
      return failure;
    } on IOException {
      return failure;
    } on FormatException {
      return failure;
    } on PlatformException {
      return failure;
    }
    return failure;
  }

  Future<void> unregister({
    required String username,
    required String host,
    required String password,
  }) async {
    if (!state.allowsAuthenticatedOperations ||
        state is AuthenticationPasswordChangeInProgress ||
        state is AuthenticationUnregisterInProgress) {
      return;
    }
    void fail(AuthMessage message) => _emit(
      AuthenticationUnregisterFailure(
        message,
        sessionAccess: _currentSessionAccess,
        savedLoginAvailability: _currentSavedLoginAvailability,
      ),
    );
    const localFailure = AuthKeyMessage(AuthMessageKey.accountDeletionFailed);
    final config = endpointConfig;
    final principal = validatedAccountAddress(_xmppService.myJid);
    if (principal == null ||
        config.isAxiImDomain != isAxiJid(principal) ||
        !config.isAxiImDomain && !config.xmppEnabled) {
      return fail(const AuthKeyMessage(AuthMessageKey.accountDeletionDisabled));
    }
    final jid = validatedAccountAddress(
      '${username.trim()}@${config.domain.trim()}',
    );
    final email = normalizedAddressValue(jid);
    if (jid == null ||
        email == null ||
        host.trim().toLowerCase() != config.domain.trim().toLowerCase() ||
        !sameNormalizedAddressValue(principal, jid)) {
      return fail(localFailure);
    }
    _emit(
      AuthenticationUnregisterInProgress(
        sessionAccess: _currentSessionAccess,
        savedLoginAvailability: _currentSavedLoginAvailability,
      ),
    );
    bool stillDeletingAccount() {
      if (state is! AuthenticationUnregisterInProgress) return false;
      if (endpointConfig == config &&
          sameNormalizedAddressValue(_xmppService.myJid, jid)) {
        return true;
      }
      _emit(AuthenticationSessionFailure(_deletionFailureFor(jid)));
      return false;
    }

    final String record;
    final _DeleteRequest request;
    final AuthMessage? failure;
    final key = _databaseCleanupKey(jid);
    try {
      final effectivePassword = passwordWasSkipped
          ? await _resolveDeviceOnlyPassword(jid: jid)
          : password;
      if (!stillDeletingAccount()) return;
      if (effectivePassword == null) {
        return fail(
          const AuthKeyMessage(AuthMessageKey.deviceOnlyPasswordUnavailable),
        );
      }
      final pending = await _credentialStore.readResult(key: key);
      if (pending is CredentialReadValue) {
        _emit(AuthenticationSessionFailure(AuthLocalCleanup(jid)));
        return;
      }
      if (pending is CredentialReadFailure) return fail(localFailure);
      final prefix = await _prepareCleanup(jid);
      if (prefix == null) return fail(localFailure);
      final linked = _linkedXmppAccountService == null
          ? <String>[]
          : (await (await _xmppService.database).getLinkedXmppAccounts(
              principalJid: jid,
            )).map((account) => account.accountJid).toList();
      record = jsonEncode([jid, prefix, linked]);
      if (!stillDeletingAccount()) return;
      final previous = _hostedDelete;
      if (config.isAxiImDomain && previous != null && previous.email == email) {
        if (!previous.passwordRejected &&
            previous.password != effectivePassword) {
          return fail(localFailure);
        }
        request = previous.passwordRejected
            ? _DeleteRequest.corrected(previous, effectivePassword)
            : previous;
      } else {
        request = _DeleteRequest(email, effectivePassword);
      }
      failure = await _deleteAccount(
        config: config,
        jid: jid,
        prefix: prefix,
        record: record,
        requestData: request,
        stillDeletingAccount: stillDeletingAccount,
      );
    } on Exception catch (error, stackTrace) {
      _log.warning('Could not prepare account deletion.', error, stackTrace);
      if (stillDeletingAccount()) fail(localFailure);
      return;
    }
    if (failure != null) {
      if (!stillDeletingAccount()) return;
      if (failure ==
              const AuthKeyMessage(
                AuthMessageKey.selfHostedAccountDeletionFailed,
              ) &&
          config.smtpEnabled) {
        _invalidateEmailReconnectGeneration();
        await _runAccountLocalCleanupStep(
          'stop interrupted mailbox',
          () => _shutdownEmailForLogout(
            jid: jid,
            clearCredentials: false,
          ).timeout(_logoutCleanupTimeout),
        );
      }
      if (stillDeletingAccount()) fail(failure);
      return;
    }
    final recorded = await _storeAndConfirm(key, record);
    if (!recorded) {
      _unrecordedCleanup = (jid: jid, record: record);
      if (!await _runAccountLocalCleanupStep(
        'save deletion confirmation',
        () => _logoutBarrierStore.confirmDeletion(request.token),
      )) {
        await _persistPendingLogoutBarrierBestEffort();
      }
    }
    if (!stillDeletingAccount()) return;
    final stopped = await _releaseDeletedAccount(jid);
    final complete =
        recorded &&
        stopped &&
        await _runAccountLocalCleanupStep(
          'account data',
          () => _finishLocalCleanup(jid, record),
        );
    _emit(
      complete
          ? const AuthenticationNone()
          : AuthenticationSessionFailure(
              _requiredCleanup ?? AuthLocalCleanup(jid),
            ),
    );
  }

  Future<String?> _resolveEmailAddress({
    required String username,
    required String host,
  }) async {
    final emailService = _emailService;
    final jid = '$username@$host';
    if (emailService != null) {
      try {
        final account = await emailService.currentAccount(jid);
        final email = account?.address.trim();
        if (email != null && email.isNotEmpty) {
          return email;
        }
      } on Exception catch (error, stackTrace) {
        _log.finer('Failed to resolve stored email address', error, stackTrace);
      }
    }
    final normalized = jid.trim();
    return normalized.isEmpty ? null : normalized;
  }

  Future<EmailPasswordRefreshResult> _updateStoredPasswords({
    required String jid,
    required String newPassword,
    required Future<EmailPasswordRefreshResult> Function(
      bool persistCredentials,
    )?
    refreshEmailPassword,
  }) async {
    if (endpointConfig.xmppEnabled) {
      _xmppService.updatePrincipalPassword(jid: jid, password: newPassword);
    }
    var availability = _currentSavedLoginAvailability;
    final rememberMe = availability == SavedLoginAvailability.available;
    try {
      if (!rememberMe) {
        if (!await _clearStoredPassword()) {
          availability = SavedLoginAvailability.storageUnavailable;
        }
      } else {
        availability = SavedLoginAvailability.storageUnavailable;
        await _persistPasswordCredentials(
          password: newPassword,
          passwordPreHashed: false,
        );
        final stored = await _readStoredLoginCredentials();
        if (stored.matches(jid) &&
            stored.password == newPassword &&
            stored.passwordPreHashed == false) {
          availability = SavedLoginAvailability.available;
        }
      }
    } on PlatformException catch (error, stackTrace) {
      _log.warning('Failed to persist updated password', error, stackTrace);
    }
    if (state case final AuthenticationComplete current) {
      _emit(
        current.copyWithExternalEmailAccounts(
          current.externalEmailAccounts,
          savedLoginAvailability: availability,
        ),
      );
    }
    if (refreshEmailPassword == null) {
      return EmailPasswordRefreshResult.confirmed;
    }
    try {
      return await refreshEmailPassword(rememberMe);
    } on EmailServiceException catch (error, stackTrace) {
      _log.warning(
        'Failed to refresh email credentials after password change',
        error,
        stackTrace,
      );
      return EmailPasswordRefreshResult.reconnectPending;
    } on EmailProvisioningException catch (error, stackTrace) {
      _log.warning(
        'Failed to refresh email credentials after password change',
        error,
        stackTrace,
      );
      return EmailPasswordRefreshResult.reconnectPending;
    } on Exception catch (error, stackTrace) {
      _log.warning(
        'Failed to refresh email credentials after password change',
        error,
        stackTrace,
      );
      return EmailPasswordRefreshResult.reconnectPending;
    }
  }

  RegisteredCredentialKey _signupVerificationKey(String jid) =>
      CredentialStore.registerKey('verify_signup_${_normalizeJid(jid)}');

  String _accountServers(EndpointConfig config) => sha256
      .convert(
        utf8.encode(
          jsonEncode([
            _buildBaseUrl(config).toString(),
            _resolveEmailProvisioningBaseUrl(config)?.toString(),
            config.imapHost,
            config.imapPort,
            config.smtpHost,
            config.smtpPort,
          ]),
        ),
      )
      .toString();

  bool _registrationRejected(int? status) =>
      status != null && status >= 400 && status < 500 && status != 408;

  bool _mailboxRegistrationRejected(
    provisioning.EmailProvisioningApiException error,
  ) =>
      error is provisioning.EmailProvisioningApiAlreadyExistsException ||
      error is provisioning.EmailProvisioningApiUnauthorizedException ||
      error is provisioning.EmailProvisioningApiInvalidConfigurationException ||
      _registrationRejected(error.statusCode);

  Future<bool> _undoXmppRegistration({
    required String username,
    required EndpointConfig config,
    required String password,
  }) async {
    final jid = _normalizeSignupKey(username, config.domain);
    final local = await _credentialStore.readResult(
      key: databasePrefixCredentialKey(jid),
    );
    if (local is! CredentialReadAbsent) return false;
    try {
      final response = await _postRegisterForm(
        primary: _buildBaseUrl(config).replace(path: '/register/delete/'),
        body: {
          _registerBodyKeyUsername: username,
          _registerBodyKeyHost: config.domain,
          _registerBodyKeyPassword: password,
        },
      );
      if (response.statusCode != 200) return false;
      return await _credentialStore.delete(key: _signupVerificationKey(jid));
    } on http.ClientException {
      return false;
    } on TimeoutException {
      return false;
    } on IOException {
      return false;
    }
  }

  static const _legacySignup = 'legacy';

  Future<bool> _ensureSignupMigration() async {
    if (_signupMigration == false) {
      _signupMigration = _migrateLegacySignupData();
    }
    return _signupMigration;
  }

  Future<bool> _migrateLegacySignupData() async {
    for (final key in const [
      'completed_signup_accounts_v1',
      'signup_draft_v1',
      'signup_draft_last_closed_at',
    ]) {
      if (!await _credentialStore.delete(
        key: CredentialStore.registerKey(key),
      )) {
        _log.warning('Failed to remove legacy signup data.');
      }
    }
    final migrated = await _migratePendingSignups();
    _signupMigration = migrated;
    return migrated;
  }

  Future<bool> _migratePendingSignups() async {
    final queue = CredentialStore.registerKey('pending_signup_rollbacks');
    final pending = await _credentialStore.readResult(key: queue);
    if (pending is! CredentialReadValue) return pending is CredentialReadAbsent;
    final Object? records;
    try {
      records = jsonDecode(pending.value);
    } on FormatException {
      return _deleteAndConfirm(queue);
    }
    if (records is! List) return _deleteAndConfirm(queue);
    final saved = await _credentialStore.readResult(key: jidStorageKey);
    if (saved is CredentialReadFailure) return false;
    for (final record in records) {
      if (record case {
        'username': final String username,
        'host': final String host,
      }) {
        final jid = validatedAccountAddress(
          _normalizeSignupKey(username, host),
        );
        if (jid == null || isAxiImAccountAddress(jid)) continue;
        final key = _signupVerificationKey(jid);
        final marker = await _credentialStore.readResult(key: key);
        if (marker is CredentialReadFailure) return false;
        if (marker is CredentialReadValue) continue;
        try {
          final secrets = await _readDatabaseSecrets(
            jid,
            failOnReadError: true,
            savedJid: saved is CredentialReadValue ? saved.value : null,
          );
          if (secrets.hasSecrets) continue;
        } on PlatformException {
          return false;
        } on FormatException {
        }
        if (!await _storeAndConfirm(key, _legacySignup)) return false;
      }
    }
    return _deleteAndConfirm(queue);
  }

  String _normalizeJid(String jid) {
    final local = addressLocalPart(jid);
    final domain = addressDomainPart(jid);
    if (local != null && domain != null) {
      return _normalizeSignupKey(local, domain);
    }
    return jid.trim().toLowerCase();
  }

  String _normalizeSignupKey(String username, String host) =>
      '${username.trim().toLowerCase()}@${host.trim().toLowerCase()}';
}

enum _CredentialDisposition {
  keep,
  wipeLoginCredentials;

  bool get shouldWipe => this == _CredentialDisposition.wipeLoginCredentials;
}

enum _EmailProvisioningMode {
  blocking,
  deferred;

  bool get isBlocking => this == _EmailProvisioningMode.blocking;

  bool get isDeferred => this == _EmailProvisioningMode.deferred;
}

enum _ProvisioningStatus {
  ready,
  pendingRecoverable,
  blockedTransient,
  blockedFatal;

  bool get shouldAbort =>
      this == _ProvisioningStatus.blockedTransient ||
      this == _ProvisioningStatus.blockedFatal;

  bool get shouldWipeCredentials => this == _ProvisioningStatus.blockedFatal;
}

enum _EmailReconnectRecovery { normal, foregroundResume }

enum _ResumeResult {
  resumed,
  blockedTransient,
  blockedFatal;

  bool get isResumed => this == _ResumeResult.resumed;

  bool get shouldWipeCredentials => this == _ResumeResult.blockedFatal;
}

class _StoredLoginCredentials {
  const _StoredLoginCredentials({
    this.jid,
    this.password,
    this.passwordPreHashed,
  });

  final String? jid;
  final String? password;
  final bool? passwordPreHashed;

  bool get hasUsableCredentials => storedLoginCredentialsAreUsable(
    jid: jid,
    password: password,
    passwordPreHashed: passwordPreHashed,
  );

  bool get hasPreHashedFlag => passwordPreHashed != null;

  bool matches(String candidateJid) =>
      hasUsableCredentials && sameNormalizedAddressValue(jid, candidateJid);
}

class _DatabaseSecrets {
  const _DatabaseSecrets({
    this.prefix,
    this.passphrase,
    this.needsCanonicalPrefix = false,
  });

  final String? prefix;
  final String? passphrase;
  final bool needsCanonicalPrefix;

  bool get hasSecrets => prefix != null && passphrase?.isNotEmpty == true;
}

class _AxiV1PasswordChangeRequest extends Equatable {
  const _AxiV1PasswordChangeRequest({
    required this.email,
    required this.oldPassword,
    required this.newPassword,
  });

  final String email;
  final String oldPassword;
  final String newPassword;

  @override
  List<Object?> get props => [email, oldPassword, newPassword];
}

final class _DeleteRequest {
  _DeleteRequest(this.email, this.password) : token = const Uuid().v4();

  _DeleteRequest.corrected(_DeleteRequest previous, this.password)
    : email = previous.email,
      token = previous.token;

  final String email;
  final String password;
  final String token;
  final String idempotencyKey = const Uuid().v4();
  bool passwordRejected = false;
}

class _AuthTransaction {
  const _AuthTransaction({
    required this.jid,
    required this.clearCredentialsOnFailure,
    this.id,
    this.xmppConnected = false,
    this.smtpProvisioned = false,
    this.committed = false,
  });

  factory _AuthTransaction.fromJson(Map<String, dynamic> json) {
    bool asBool(Object? value) {
      if (value is bool) {
        return value;
      }
      if (value is String) {
        return value.toLowerCase().trim() == 'true';
      }
      if (value is num) {
        return value != 0;
      }
      return false;
    }

    return _AuthTransaction(
      id: (json['id'] as String?)?.trim(),
      jid: (json['jid'] as String? ?? '').trim(),
      clearCredentialsOnFailure: asBool(
        json['clearCredentialsOnFailure'] ??
            json['clearEmailCredentialsOnFailure'],
      ),
      xmppConnected: asBool(json['xmppConnected']),
      smtpProvisioned: asBool(json['smtpProvisioned']),
      committed: asBool(json['committed']),
    );
  }

  final String? id;
  final String jid;
  final bool xmppConnected;
  final bool smtpProvisioned;
  final bool committed;
  final bool clearCredentialsOnFailure;

  Map<String, dynamic> toJson() => {
    'id': id,
    'jid': jid,
    'xmppConnected': xmppConnected,
    'smtpProvisioned': smtpProvisioned,
    'committed': committed,
    'clearCredentialsOnFailure': clearCredentialsOnFailure,
  };

  _AuthTransaction copyWith({
    bool? xmppConnected,
    bool? smtpProvisioned,
    bool? committed,
    bool? clearCredentialsOnFailure,
  }) {
    return _AuthTransaction(
      id: id,
      jid: jid,
      xmppConnected: xmppConnected ?? this.xmppConnected,
      smtpProvisioned: smtpProvisioned ?? this.smtpProvisioned,
      committed: committed ?? this.committed,
      clearCredentialsOnFailure:
          clearCredentialsOnFailure ?? this.clearCredentialsOnFailure,
    );
  }

  bool hasSameIdentity(_AuthTransaction other) {
    final currentId = id;
    final otherId = other.id;
    if (currentId != null && currentId.isNotEmpty) {
      return currentId == otherId;
    }
    if (otherId != null && otherId.isNotEmpty) {
      return false;
    }
    return jid == other.jid &&
        xmppConnected == other.xmppConnected &&
        smtpProvisioned == other.smtpProvisioned &&
        committed == other.committed &&
        clearCredentialsOnFailure == other.clearCredentialsOnFailure;
  }
}

final class _AuthenticationAttempt {
  _AuthenticationAttempt({required this.backgroundOnly});

  final bool backgroundOnly;
  final completion = Completer<void>();
  final cancelled = Completer<void>();
  final _budget = Stopwatch();
  String? principalJid;
  ({RegisteredCredentialKey key, AuthMessageKey failure})? verification;
  AuthMessage? rejection;
  bool ownsPrincipalSession = false;
  Future<void>? nativeCleanup;

  AuthKeyMessage mailFailure(AuthMessageKey key) =>
      AuthKeyMessage(verification?.failure ?? key);

  void bindPrincipal(String value) {
    if (validatedAccountAddress(value) != value ||
        (principalJid != null && principalJid != value)) {
      throw StateError('Authentication attempt principal is inconsistent.');
    }
    principalJid = value;
  }

  void startDeadline() {
    if (!_budget.isRunning) _budget.start();
  }

  Duration remaining(Duration timeout) {
    if (!_budget.isRunning) {
      throw StateError('Authentication deadline has not started.');
    }
    final duration = timeout - _budget.elapsed;
    if (duration <= Duration.zero) {
      throw TimeoutException('Authentication deadline exceeded.');
    }
    return duration;
  }

  void cancel() {
    if (!cancelled.isCompleted) cancelled.complete();
  }

  void reject(AuthMessage failure) {
    rejection = failure;
    cancel();
  }

  void throwIfCancelled() {
    if (cancelled.isCompleted) throw const BackgroundRestoreCancelled();
  }
}
