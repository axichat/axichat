// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'authentication_cubit.dart';

enum ExternalEmailAccountAction { idle, connecting, updatingPassword, removing }

final class ExternalEmailAccountManagementState extends Equatable {
  const ExternalEmailAccountManagementState({
    this.accounts = ExternalEmailAccountsSnapshot.empty,
    this.action = ExternalEmailAccountAction.idle,
    this.externalSendingAvailable = false,
    this.backfillingAddresses = const <String>[],
    this.actionAddress,
    this.failure,
  });

  final ExternalEmailAccountsSnapshot accounts;
  final ExternalEmailAccountAction action;
  final bool externalSendingAvailable;
  final List<String> backfillingAddresses;
  final String? actionAddress;
  final ExternalEmailAccountFailure? failure;

  ExternalEmailAccountManagementState copyWith({
    required String? actionAddress,
    ExternalEmailAccountsSnapshot? accounts,
    ExternalEmailAccountAction? action,
    bool? externalSendingAvailable,
    List<String>? backfillingAddresses,
    ExternalEmailAccountFailure? failure,
    bool clearFailure = false,
  }) => ExternalEmailAccountManagementState(
    accounts: accounts ?? this.accounts,
    action: action ?? this.action,
    externalSendingAvailable:
        externalSendingAvailable ?? this.externalSendingAvailable,
    backfillingAddresses: backfillingAddresses ?? this.backfillingAddresses,
    actionAddress: actionAddress,
    failure: clearFailure ? null : failure ?? this.failure,
  );

  @override
  List<Object?> get props => <Object?>[
    accounts,
    action,
    externalSendingAvailable,
    backfillingAddresses,
    actionAddress,
    failure,
  ];
}

sealed class AuthenticationState extends Equatable {
  const AuthenticationState({this.config = const EndpointConfig()});

  final EndpointConfig config;

  String get server => config.domain;

  bool get allowsAuthenticatedOperations =>
      this is AuthenticationComplete &&
      this is! AuthenticationExplicitLogoutInProgress;

  bool get allowsForegroundAccess =>
      allowsAuthenticatedOperations &&
      (this as AuthenticationComplete).foregroundAccess;

  AuthenticationState copyWithConfig(EndpointConfig config);

  @override
  List<Object?> get props => [config];
}

final class AuthenticationNone extends AuthenticationState {
  const AuthenticationNone({super.config});

  @override
  AuthenticationNone copyWithConfig(EndpointConfig config) =>
      AuthenticationNone(config: config);

  @override
  List<Object?> get props => [config];
}

final class AuthenticationCredentialStorageUnavailable
    extends AuthenticationState {
  const AuthenticationCredentialStorageUnavailable({super.config});

  @override
  AuthenticationCredentialStorageUnavailable copyWithConfig(
    EndpointConfig config,
  ) => AuthenticationCredentialStorageUnavailable(config: config);
}

abstract final class AuthenticationInProgress extends AuthenticationState {
  const AuthenticationInProgress({super.config});

  @override
  AuthenticationInProgress copyWithConfig(EndpointConfig config);
}

final class AuthenticationSessionEnding extends AuthenticationInProgress {
  const AuthenticationSessionEnding({super.config});

  @override
  AuthenticationSessionEnding copyWithConfig(EndpointConfig config) =>
      AuthenticationSessionEnding(config: config);
}

final class AuthenticationLogInInProgress extends AuthenticationInProgress {
  const AuthenticationLogInInProgress({
    this.fromSignup = false,
    this.usingStoredCredentials = false,
    super.config,
  });

  final bool fromSignup;
  final bool usingStoredCredentials;

  @override
  AuthenticationLogInInProgress copyWithConfig(EndpointConfig config) =>
      AuthenticationLogInInProgress(
        fromSignup: fromSignup,
        usingStoredCredentials: usingStoredCredentials,
        config: config,
      );

  @override
  List<Object?> get props => [config, fromSignup, usingStoredCredentials];
}

final class AuthenticationSignUpInProgress extends AuthenticationInProgress {
  const AuthenticationSignUpInProgress({
    this.fromSubmission = true,
    super.config,
  });

  final bool fromSubmission;

  @override
  AuthenticationSignUpInProgress copyWithConfig(EndpointConfig config) =>
      AuthenticationSignUpInProgress(
        fromSubmission: fromSubmission,
        config: config,
      );

  @override
  List<Object?> get props => [config, fromSubmission];
}

final class AuthenticationComplete extends AuthenticationState {
  const AuthenticationComplete({
    this.notice,
    this.foregroundAccess = true,
    this.foregroundRestoring = false,
    this.foregroundFailure,
    this.externalEmailAccounts = const ExternalEmailAccountManagementState(),
    super.config,
  });

  final AuthMessage? notice;
  final bool foregroundAccess;
  final bool foregroundRestoring;
  final AuthMessage? foregroundFailure;
  final ExternalEmailAccountManagementState externalEmailAccounts;

  AuthenticationComplete copyWithExternalEmailAccounts(
    ExternalEmailAccountManagementState externalEmailAccounts, {
    bool? foregroundAccess,
    bool? foregroundRestoring,
    AuthMessage? foregroundFailure,
    bool clearForegroundFailure = false,
  }) => switch (this) {
    AuthenticationExplicitLogoutInProgress() =>
      AuthenticationExplicitLogoutInProgress(
        config: config,
        externalEmailAccounts: externalEmailAccounts,
        foregroundAccess: foregroundAccess ?? this.foregroundAccess,
        foregroundRestoring: foregroundRestoring ?? this.foregroundRestoring,
        foregroundFailure: clearForegroundFailure
            ? null
            : foregroundFailure ?? this.foregroundFailure,
      ),
    AuthenticationCompleteFromSignup() => AuthenticationCompleteFromSignup(
      config: config,
      notice: notice,
      externalEmailAccounts: externalEmailAccounts,
      foregroundAccess: foregroundAccess ?? this.foregroundAccess,
      foregroundRestoring: foregroundRestoring ?? this.foregroundRestoring,
      foregroundFailure: clearForegroundFailure
          ? null
          : foregroundFailure ?? this.foregroundFailure,
    ),
    AuthenticationPasswordChangeSuccess(:final message) =>
      AuthenticationPasswordChangeSuccess(
        message,
        config: config,
        externalEmailAccounts: externalEmailAccounts,
        foregroundAccess: foregroundAccess ?? this.foregroundAccess,
        foregroundRestoring: foregroundRestoring ?? this.foregroundRestoring,
        foregroundFailure: clearForegroundFailure
            ? null
            : foregroundFailure ?? this.foregroundFailure,
      ),
    AuthenticationPasswordChangeInProgress() =>
      AuthenticationPasswordChangeInProgress(
        config: config,
        externalEmailAccounts: externalEmailAccounts,
        foregroundAccess: foregroundAccess ?? this.foregroundAccess,
        foregroundRestoring: foregroundRestoring ?? this.foregroundRestoring,
        foregroundFailure: clearForegroundFailure
            ? null
            : foregroundFailure ?? this.foregroundFailure,
      ),
    AuthenticationPasswordChangeFailure(:final message) =>
      AuthenticationPasswordChangeFailure(
        message,
        config: config,
        externalEmailAccounts: externalEmailAccounts,
        foregroundAccess: foregroundAccess ?? this.foregroundAccess,
        foregroundRestoring: foregroundRestoring ?? this.foregroundRestoring,
        foregroundFailure: clearForegroundFailure
            ? null
            : foregroundFailure ?? this.foregroundFailure,
      ),
    AuthenticationUnregisterInProgress() => AuthenticationUnregisterInProgress(
      config: config,
      externalEmailAccounts: externalEmailAccounts,
      foregroundAccess: foregroundAccess ?? this.foregroundAccess,
      foregroundRestoring: foregroundRestoring ?? this.foregroundRestoring,
      foregroundFailure: clearForegroundFailure
          ? null
          : foregroundFailure ?? this.foregroundFailure,
    ),
    AuthenticationUnregisterFailure(:final message) =>
      AuthenticationUnregisterFailure(
        message,
        config: config,
        externalEmailAccounts: externalEmailAccounts,
        foregroundAccess: foregroundAccess ?? this.foregroundAccess,
        foregroundRestoring: foregroundRestoring ?? this.foregroundRestoring,
        foregroundFailure: clearForegroundFailure
            ? null
            : foregroundFailure ?? this.foregroundFailure,
      ),
    AuthenticationComplete() => AuthenticationComplete(
      config: config,
      notice: notice,
      externalEmailAccounts: externalEmailAccounts,
      foregroundAccess: foregroundAccess ?? this.foregroundAccess,
      foregroundRestoring: foregroundRestoring ?? this.foregroundRestoring,
      foregroundFailure: clearForegroundFailure
          ? null
          : foregroundFailure ?? this.foregroundFailure,
    ),
  };

  @override
  AuthenticationComplete copyWithConfig(EndpointConfig config) =>
      AuthenticationComplete(
        config: config,
        notice: notice,
        externalEmailAccounts: externalEmailAccounts,
        foregroundAccess: foregroundAccess,
        foregroundRestoring: foregroundRestoring,
        foregroundFailure: foregroundFailure,
      );

  @override
  List<Object?> get props => [
    config,
    notice,
    externalEmailAccounts,
    foregroundAccess,
    foregroundRestoring,
    foregroundFailure,
  ];
}

final class AuthenticationExplicitLogoutInProgress
    extends AuthenticationComplete {
  const AuthenticationExplicitLogoutInProgress({
    super.externalEmailAccounts,
    super.foregroundAccess,
    super.foregroundRestoring,
    super.foregroundFailure,
    super.config,
  });

  @override
  AuthenticationExplicitLogoutInProgress copyWithConfig(
    EndpointConfig config,
  ) => AuthenticationExplicitLogoutInProgress(
    config: config,
    externalEmailAccounts: externalEmailAccounts,
    foregroundAccess: foregroundAccess,
    foregroundRestoring: foregroundRestoring,
    foregroundFailure: foregroundFailure,
  );
}

final class AuthenticationCompleteFromSignup extends AuthenticationComplete {
  const AuthenticationCompleteFromSignup({
    super.notice,
    super.externalEmailAccounts,
    super.foregroundAccess,
    super.foregroundRestoring,
    super.foregroundFailure,
    super.config,
  });

  @override
  AuthenticationCompleteFromSignup copyWithConfig(EndpointConfig config) =>
      AuthenticationCompleteFromSignup(
        config: config,
        notice: notice,
        externalEmailAccounts: externalEmailAccounts,
        foregroundAccess: foregroundAccess,
        foregroundRestoring: foregroundRestoring,
        foregroundFailure: foregroundFailure,
      );

  @override
  List<Object?> get props => [
    config,
    notice,
    externalEmailAccounts,
    foregroundAccess,
    foregroundRestoring,
    foregroundFailure,
  ];
}

final class AuthenticationPasswordChangeSuccess extends AuthenticationComplete {
  const AuthenticationPasswordChangeSuccess(
    this.message, {
    super.externalEmailAccounts,
    super.foregroundAccess,
    super.foregroundRestoring,
    super.foregroundFailure,
    super.config,
  });

  final AuthMessage message;

  @override
  AuthenticationPasswordChangeSuccess copyWithConfig(EndpointConfig config) =>
      AuthenticationPasswordChangeSuccess(
        message,
        config: config,
        externalEmailAccounts: externalEmailAccounts,
        foregroundAccess: foregroundAccess,
        foregroundRestoring: foregroundRestoring,
        foregroundFailure: foregroundFailure,
      );

  @override
  List<Object?> get props => [
    config,
    message,
    externalEmailAccounts,
    foregroundAccess,
    foregroundRestoring,
    foregroundFailure,
  ];
}

final class AuthenticationPasswordChangeInProgress
    extends AuthenticationComplete {
  const AuthenticationPasswordChangeInProgress({
    super.externalEmailAccounts,
    super.foregroundAccess,
    super.foregroundRestoring,
    super.foregroundFailure,
    super.config,
  });

  @override
  AuthenticationPasswordChangeInProgress copyWithConfig(
    EndpointConfig config,
  ) => AuthenticationPasswordChangeInProgress(
    config: config,
    externalEmailAccounts: externalEmailAccounts,
    foregroundAccess: foregroundAccess,
    foregroundRestoring: foregroundRestoring,
    foregroundFailure: foregroundFailure,
  );

  @override
  List<Object?> get props => [
    config,
    externalEmailAccounts,
    foregroundAccess,
    foregroundRestoring,
    foregroundFailure,
  ];
}

final class AuthenticationPasswordChangeFailure extends AuthenticationComplete {
  const AuthenticationPasswordChangeFailure(
    this.message, {
    super.externalEmailAccounts,
    super.foregroundAccess,
    super.foregroundRestoring,
    super.foregroundFailure,
    super.config,
  });

  final AuthMessage message;

  @override
  AuthenticationPasswordChangeFailure copyWithConfig(EndpointConfig config) =>
      AuthenticationPasswordChangeFailure(
        message,
        config: config,
        externalEmailAccounts: externalEmailAccounts,
        foregroundAccess: foregroundAccess,
        foregroundRestoring: foregroundRestoring,
        foregroundFailure: foregroundFailure,
      );

  @override
  List<Object?> get props => [
    config,
    message,
    externalEmailAccounts,
    foregroundAccess,
    foregroundRestoring,
    foregroundFailure,
  ];
}

final class AuthenticationUnregisterInProgress extends AuthenticationComplete {
  const AuthenticationUnregisterInProgress({
    super.externalEmailAccounts,
    super.foregroundAccess,
    super.foregroundRestoring,
    super.foregroundFailure,
    super.config,
  });

  @override
  AuthenticationUnregisterInProgress copyWithConfig(EndpointConfig config) =>
      AuthenticationUnregisterInProgress(
        config: config,
        externalEmailAccounts: externalEmailAccounts,
        foregroundAccess: foregroundAccess,
        foregroundRestoring: foregroundRestoring,
        foregroundFailure: foregroundFailure,
      );

  @override
  List<Object?> get props => [
    config,
    externalEmailAccounts,
    foregroundAccess,
    foregroundRestoring,
    foregroundFailure,
  ];
}

final class AuthenticationUnregisterFailure extends AuthenticationComplete {
  const AuthenticationUnregisterFailure(
    this.message, {
    super.externalEmailAccounts,
    super.foregroundAccess,
    super.foregroundRestoring,
    super.foregroundFailure,
    super.config,
  });

  final AuthMessage message;

  @override
  AuthenticationUnregisterFailure copyWithConfig(EndpointConfig config) =>
      AuthenticationUnregisterFailure(
        message,
        config: config,
        externalEmailAccounts: externalEmailAccounts,
        foregroundAccess: foregroundAccess,
        foregroundRestoring: foregroundRestoring,
        foregroundFailure: foregroundFailure,
      );

  @override
  List<Object?> get props => [
    config,
    message,
    externalEmailAccounts,
    foregroundAccess,
    foregroundRestoring,
    foregroundFailure,
  ];
}

final class AuthenticationFailure extends AuthenticationState {
  const AuthenticationFailure(this.message, {super.config});

  final AuthMessage message;

  @override
  AuthenticationFailure copyWithConfig(EndpointConfig config) =>
      AuthenticationFailure(message, config: config);

  @override
  List<Object?> get props => [config, message];
}

final class AuthenticationSessionFailure extends AuthenticationFailure {
  const AuthenticationSessionFailure(super.message, {super.config});

  @override
  AuthenticationSessionFailure copyWithConfig(EndpointConfig config) =>
      AuthenticationSessionFailure(message, config: config);
}

final class AuthenticationSignupFailure extends AuthenticationState {
  const AuthenticationSignupFailure(
    this.message, {
    this.isCleanupBlocked = false,
    super.config,
  });

  final AuthMessage message;
  final bool isCleanupBlocked;

  @override
  AuthenticationSignupFailure copyWithConfig(EndpointConfig config) =>
      AuthenticationSignupFailure(
        message,
        isCleanupBlocked: isCleanupBlocked,
        config: config,
      );

  @override
  List<Object?> get props => [config, message, isCleanupBlocked];
}
