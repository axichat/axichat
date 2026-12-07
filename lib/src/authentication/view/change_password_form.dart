// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/authentication/password_safety.dart';
import 'package:axichat/src/authentication/view/password_safety_widgets.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/connectivity/bloc/connectivity_cubit.dart';
import 'package:axichat/src/email/models/email_sync_state.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class ChangePasswordForm extends StatefulWidget {
  const ChangePasswordForm({super.key});

  static String title(AppLocalizations l10n) => l10n.profileChangePassword;

  @override
  State<ChangePasswordForm> createState() => _ChangePasswordFormState();
}

class _ChangePasswordFormState extends State<ChangePasswordForm> {
  final _formKey = GlobalKey<FormState>();
  final _passwordRiskFocusNode = FocusNode();
  late TextEditingController _passwordTextController;
  late TextEditingController _newPasswordTextController;
  late TextEditingController _newPassword2TextController;
  AuthPasswordRisk? _acknowledgedPasswordRisk;
  PasswordBreachCheckResult? _breachCheckResult;
  String? _lastBreachCheckedPassword;
  String _lastNewPasswordValue = '';
  bool _passwordSafetyCheckInProgress = false;
  bool _showPasswordRiskPrompt = false;
  bool _showPasswordRiskError = false;
  int _passwordRiskResetTick = 0;

  @override
  void initState() {
    super.initState();
    _passwordTextController = TextEditingController();
    _newPasswordTextController = TextEditingController()
      ..addListener(_handleNewPasswordChanged);
    _newPassword2TextController = TextEditingController();
  }

  @override
  void dispose() {
    _passwordRiskFocusNode.dispose();
    _passwordTextController.dispose();
    _newPasswordTextController.dispose();
    _newPassword2TextController.dispose();
    super.dispose();
  }

  void _handleNewPasswordChanged() {
    if (!mounted) return;
    final password = _newPasswordTextController.text;
    if (_lastNewPasswordValue == password) {
      return;
    }
    setState(() {
      _lastNewPasswordValue = password;
      _acknowledgedPasswordRisk = null;
      _showPasswordRiskPrompt = false;
      _showPasswordRiskError = false;
      _passwordRiskResetTick++;
      if (_lastBreachCheckedPassword != password) {
        _breachCheckResult = null;
        _lastBreachCheckedPassword = null;
      }
    });
  }

  AuthPasswordAssessment get _newPasswordAssessment =>
      assessAuthPassword(_newPasswordTextController.text);

  PasswordBreachCheckResult? get _currentBreachCheckResult =>
      _lastBreachCheckedPassword == _newPasswordTextController.text
      ? _breachCheckResult
      : null;

  AuthPasswordRisk? _passwordRisk({required bool usesStrictPasswordPolicy}) {
    if (!usesStrictPasswordPolicy) {
      return null;
    }
    return authPasswordRiskForHostedPolicy(
      assessment: _newPasswordAssessment,
      breachCheckResult: _currentBreachCheckResult,
    );
  }

  bool _passwordRiskAcknowledged(AuthPasswordRisk? risk) =>
      risk != null && _acknowledgedPasswordRisk == risk;

  void _clearPasswordSafetyState() {
    _acknowledgedPasswordRisk = null;
    _breachCheckResult = null;
    _lastBreachCheckedPassword = null;
    _showPasswordRiskPrompt = false;
    _showPasswordRiskError = false;
    _passwordRiskResetTick++;
  }

  bool _emailIsUnready(ConnectivityState state) =>
      state.emailEnabled &&
      (!state.hasActiveEmailSession ||
          state.isNetworkUnavailable ||
          state.emailState.status != EmailSyncStatus.ready);

  Future<void> _onPressed(BuildContext context) async {
    if (_passwordSafetyCheckInProgress ||
        context.read<AuthenticationCubit>().state
            is AuthenticationPasswordChangeInProgress) {
      return;
    }
    if (context.explainDisabledEdit(
      _emailIsUnready(context.read<ConnectivityCubit>().state)
          ? context.l10n.authPasswordChangeEmailNotReady
          : null,
    )) {
      return;
    }
    final focusScope = FocusScope.of(context);
    final origin = focusScope.focusedControlInTree;
    final form = _formKey.currentState;
    if (form == null || !form.validateAndFocus()) return;
    final locate = context.read;
    final settingsState = locate<SettingsCubit>().state;
    final usesStrictPasswordPolicy = settingsState.endpointConfig.isAxiImDomain;
    final passwordSnapshot = _newPasswordTextController.text;
    if (usesStrictPasswordPolicy && _currentBreachCheckResult == null) {
      setState(() {
        _passwordSafetyCheckInProgress = true;
      });
      final breachCheckResult = await locate<AuthenticationCubit>()
          .checkPasswordBreach(password: passwordSnapshot);
      if (!mounted) return;
      if (_newPasswordTextController.text != passwordSnapshot) {
        setState(() {
          _passwordSafetyCheckInProgress = false;
        });
        return;
      }
      setState(() {
        _passwordSafetyCheckInProgress = false;
        _breachCheckResult = breachCheckResult;
        _lastBreachCheckedPassword = passwordSnapshot;
      });
    }
    final passwordRisk = _passwordRisk(
      usesStrictPasswordPolicy: usesStrictPasswordPolicy,
    );
    if (passwordRisk != null && !_passwordRiskAcknowledged(passwordRisk)) {
      setState(() {
        _showPasswordRiskPrompt = true;
        _showPasswordRiskError = true;
      });
      if (origin != null && focusScope.focusedControlInTree == origin) {
        _passwordRiskFocusNode.requestFocus();
      }
      return;
    }
    final passwordWasSkipped = locate<AuthenticationCubit>().passwordWasSkipped;
    final submission = (
      oldPassword: _passwordTextController.text,
      password: _newPasswordTextController.text,
      password2: _newPassword2TextController.text,
    );
    final succeeded = await locate<AuthenticationCubit>().changePassword(
      username: locate<ProfileCubit>().state.username,
      host: settingsState.endpointConfig.domain,
      oldPassword: passwordWasSkipped ? '' : submission.oldPassword,
      password: submission.password,
      password2: submission.password2,
    );
    if (!mounted || !succeeded) return;
    if (_passwordTextController.text == submission.oldPassword) {
      _passwordTextController.clear();
    }
    if (_newPasswordTextController.text == submission.password) {
      _newPasswordTextController.clear();
      setState(_clearPasswordSafetyState);
    }
    if (_newPassword2TextController.text == submission.password2) {
      _newPassword2TextController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final emailUnready = context.select<ConnectivityCubit, bool>(
      (cubit) => _emailIsUnready(cubit.state),
    );
    return BlocBuilder<AuthenticationCubit, AuthenticationState>(
      builder: (context, state) {
        final loading = state is AuthenticationPasswordChangeInProgress;
        final submitting = loading || _passwordSafetyCheckInProgress;
        final passwordWasSkipped = context.select<AuthenticationCubit, bool>(
          (cubit) => cubit.passwordWasSkipped,
        );
        final usesStrictPasswordPolicy = context.select<SettingsCubit, bool>(
          (cubit) => cubit.state.endpointConfig.isAxiImDomain,
        );
        final passwordRisk = _passwordRisk(
          usesStrictPasswordPolicy: usesStrictPasswordPolicy,
        );
        final visiblePasswordRisk = _showPasswordRiskPrompt
            ? passwordRisk
            : null;
        final spacing = context.spacing;
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: context.designMode.isRefined
                  ? context.sizing.authFormMaxWidth
                  : double.infinity,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: context.designMode.isRefined
                    ? CrossAxisAlignment.stretch
                    : CrossAxisAlignment.center,
                children: [
                  Padding(
                    padding: context.designMode.isRefined
                        ? EdgeInsets.symmetric(horizontal: spacing.s)
                        : EdgeInsets.zero,
                    child: Text(
                      ChangePasswordForm.title(context.l10n),
                      style: context.designMode.isRefined
                          ? context.textTheme.authTitle
                          : context.textTheme.h3,
                    ),
                  ),
                  if (state is AuthenticationPasswordChangeSuccess)
                    Padding(
                      padding: EdgeInsets.all(spacing.s),
                      child: Text(
                        state.message.resolve(context.l10n),
                        textAlign: context.designMode.isRefined
                            ? TextAlign.start
                            : TextAlign.center,
                        style: context.designMode.isRefined
                            ? context.textTheme.supporting
                            : null,
                      ),
                    )
                  else
                    SizedBox(height: spacing.l),
                  if (passwordWasSkipped)
                    Padding(
                      padding: EdgeInsets.all(spacing.s),
                      child: Text(
                        context.l10n.authDeviceOnlyPasswordManagedChangeHint,
                        textAlign: context.designMode.isRefined
                            ? TextAlign.start
                            : TextAlign.center,
                        style: context.designMode.isRefined
                            ? context.textTheme.supporting
                            : context.textTheme.small,
                      ),
                    ),
                  if (state is AuthenticationPasswordChangeFailure)
                    Padding(
                      padding: EdgeInsets.all(spacing.s),
                      child: Text(
                        state.message.resolve(context.l10n),
                        textAlign: context.designMode.isRefined
                            ? TextAlign.start
                            : TextAlign.center,
                        style: context.textTheme.small.copyWith(
                          color: context.colorScheme.destructive,
                        ),
                      ),
                    ),
                  if (!passwordWasSkipped)
                    Padding(
                      padding: context.designMode.isRefined
                          ? EdgeInsets.fromLTRB(
                              spacing.s,
                              spacing.s,
                              spacing.s,
                              spacing.l,
                            )
                          : EdgeInsets.all(spacing.s),
                      child: PasswordInput(
                        autofocus: false,
                        placeholder:
                            context.l10n.authPasswordCurrentPlaceholder,
                        readOnly: submitting,
                        controller: _passwordTextController,
                        maxLength: null,
                        autofillHints: const [AutofillHints.password],
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.all(spacing.s),
                    child: PasswordInput(
                      autofocus: false,
                      placeholder: context.l10n.authPasswordNewPlaceholder,
                      readOnly: submitting,
                      controller: _newPasswordTextController,
                      autofillHints: const [AutofillHints.newPassword],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.all(spacing.s),
                    child: PasswordInput(
                      placeholder:
                          context.l10n.authPasswordConfirmNewPlaceholder,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _onPressed(context),
                      readOnly: submitting,
                      controller: _newPassword2TextController,
                      autofillHints: const [AutofillHints.newPassword],
                      validator: (value) {
                        final newPassword = _newPasswordTextController.text;
                        if (value != null &&
                            newPassword.isNotEmpty &&
                            value != newPassword) {
                          return context.l10n.authPasswordsMismatch;
                        }
                        return null;
                      },
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.all(spacing.s),
                    child: AuthPasswordStrengthMeter(
                      assessment: _newPasswordAssessment,
                      showBreachWarning:
                          visiblePasswordRisk == AuthPasswordRisk.breached,
                      showSafetyUnavailableWarning:
                          visiblePasswordRisk == AuthPasswordRisk.unavailable,
                      animationDuration: baseAnimationDuration,
                    ),
                  ),
                  Padding(
                    padding:
                        context.designMode.isRefined &&
                            visiblePasswordRisk == null
                        ? EdgeInsets.zero
                        : EdgeInsets.all(spacing.s),
                    child: AuthPasswordRiskNotice(
                      focusNode: _passwordRiskFocusNode,
                      risk: visiblePasswordRisk,
                      allowed: _passwordRiskAcknowledged(visiblePasswordRisk),
                      enabled: true,
                      busy: submitting,
                      showError: _showPasswordRiskError,
                      animationDuration: baseAnimationDuration,
                      resetTick: _passwordRiskResetTick,
                      onChanged: (value) {
                        setState(() {
                          _acknowledgedPasswordRisk = value
                              ? visiblePasswordRisk
                              : null;
                          if (value) {
                            _showPasswordRiskError = false;
                          }
                        });
                      },
                    ),
                  ),
                  SizedBox(
                    height: context.designMode.isRefined
                        ? spacing.l
                        : spacing.s,
                  ),
                  Padding(
                    padding: context.designMode.isRefined
                        ? EdgeInsets.symmetric(horizontal: spacing.s)
                        : EdgeInsets.zero,
                    child: AxiButton.primary(
                      widthBehavior: context.designMode.isRefined
                          ? AxiButtonWidth.expand
                          : AxiButtonWidth.fit,
                      loading: submitting,
                      disabledReason: !submitting && emailUnready
                          ? context.l10n.authPasswordChangeEmailNotReady
                          : null,
                      onPressed: submitting || emailUnready
                          ? null
                          : () => _onPressed(context),
                      child: Text(context.l10n.profileChangePassword),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
