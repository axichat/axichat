// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:math' as math;
import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/authentication/view/endpoint_config_sheet.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/authentication_validation.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/service_advisory/view/service_advisory_notice.dart';
import 'package:axichat/src/service_advisory/bloc/service_advisory_cubit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class LoginForm extends StatefulWidget {
  const LoginForm({
    super.key,
    this.onSubmitStart,
    this.onEdited,
    this.onTargetChanged,
    this.onRecovery,
    this.busy = false,
    this.enabled = true,
  });

  final VoidCallback? onSubmitStart;
  final VoidCallback? onEdited;
  final ValueChanged<EndpointConfig?>? onTargetChanged;
  final VoidCallback? onRecovery;
  final bool busy;
  final bool enabled;

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final _formKey = GlobalKey<FormState>();
  final _usernameFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  late TextEditingController _jidTextController;
  late TextEditingController _passwordTextController;
  final _rememberMeFieldKey = GlobalKey<FormFieldState<bool>>();

  bool rememberMe = true;
  String? _rememberedPrincipal;
  bool _manualLogin = false;

  @override
  void initState() {
    super.initState();
    _jidTextController = TextEditingController();
    _passwordTextController = TextEditingController();
    _jidTextController.addListener(_handleEditing);
    _passwordTextController.addListener(_handleEditing);
    _restoreRememberMePreference();
    _restoreRememberedPrincipal();
  }

  Future<void> _restoreRememberMePreference() async {
    final preference = await context
        .read<AuthenticationCubit>()
        .loadRememberMeChoice();
    if (!mounted) return;
    setState(() {
      rememberMe = preference;
    });
    _rememberMeFieldKey.currentState?.didChange(preference);
  }

  Future<void> _restoreRememberedPrincipal() async {
    final principal = await context
        .read<AuthenticationCubit>()
        .rememberedPrincipal();
    if (!mounted || _manualLogin || principal == null) return;
    _prefillUsername(principal);
  }

  void _prefillUsername(String principal) {
    if (_jidTextController.text.isNotEmpty ||
        _passwordTextController.text.isNotEmpty) {
      return;
    }
    final username = addressLocalPart(principal);
    if (username == null) return;
    final config = context.read<AuthenticationCubit>().state.config;
    if (!sameBareAddress(
      principal,
      validatedAccountAddress('$username@${config.domain}'),
    )) {
      return;
    }
    _jidTextController.removeListener(_handleEditing);
    setState(() {
      _rememberedPrincipal = principal;
      _jidTextController.text = username;
    });
    _jidTextController.addListener(_handleEditing);
    _notifyTargetChanged();
  }

  void _handleEditing() {
    widget.onEdited?.call();
    _notifyTargetChanged();
  }

  bool get _usingRememberedPrincipal {
    if (_manualLogin ||
        context.read<AuthenticationCubit>().state is AuthenticationFailure ||
        !rememberMe ||
        _rememberedPrincipal == null ||
        _passwordTextController.text.isNotEmpty) {
      return false;
    }
    final username = normalizeAddress(_jidTextController.text);
    final config = context.read<AuthenticationCubit>().state.config;
    return username != null &&
        validatedAccountAddress('$username@${config.domain}') ==
            _rememberedPrincipal;
  }

  void _notifyTargetChanged() {
    final config = context.read<AuthenticationCubit>().state.config;
    final username = _usernameForInput(_jidTextController.text, config);
    context.read<ServiceAdvisoryCubit>().setAccount(
      username == null ? null : '$username@${config.domain}',
    );
    widget.onTargetChanged?.call(username == null ? null : config);
  }

  @override
  void dispose() {
    _usernameFocusNode.dispose();
    _passwordFocusNode.dispose();
    _jidTextController.dispose();
    _passwordTextController.dispose();
    super.dispose();
  }

  void _onPressed() {
    if (_usingRememberedPrincipal) {
      widget.onSubmitStart?.call();
      context.read<AuthenticationCubit>().login();
      return;
    }
    final formState = _formKey.currentState;
    if (formState == null || !formState.validateAndFocus()) {
      return;
    }
    final endpointConfig = context.read<AuthenticationCubit>().state.config;
    final username = _usernameForInput(
      _jidTextController.value.text,
      endpointConfig,
    );
    if (username == null) {
      return;
    }
    widget.onSubmitStart?.call();
    widget.onTargetChanged?.call(endpointConfig);
    context.read<AuthenticationCubit>().login(
      username: username,
      password: _passwordTextController.value.text,
      rememberMe: rememberMe,
      endpointConfigOverride: endpointConfig,
    );
  }

  String? _usernameForInput(String value, EndpointConfig endpointConfig) {
    final normalized = normalizeAddress(value);
    if (normalized == null ||
        !loginUsernameIsValid(normalized) ||
        validatedAccountAddress('$normalized@${endpointConfig.domain}') ==
            null) {
      return null;
    }
    return normalized.toLowerCase();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthenticationCubit, AuthenticationState>(
      listener: (_, state) {
        _notifyTargetChanged();
        if (state case AuthenticationFailure(
          message: AuthKeyMessage(
            key: AuthMessageKey.invalidCredentials ||
                AuthMessageKey.emailAuthFailed,
          ),
        )) {
          _rememberedPrincipal = null;
        }
      },
      builder: (context, state) {
        final loading =
            state is AuthenticationInProgress &&
                state is! AuthenticationSessionEnding ||
            state is AuthenticationComplete &&
                (state.foregroundRestoring || state.foregroundAccess);
        final isBusy = widget.busy || loading;
        final formEnabled = widget.enabled && !isBusy;
        final showRecovery =
            state.config.isAxiImDomain && widget.onRecovery != null;
        final spacing = context.spacing;
        final sizing = context.sizing;
        final horizontalPadding = EdgeInsets.zero;
        final sectionGap =
            MediaQuery.sizeOf(context).height < compactDeviceBreakpoint
            ? spacing.s
            : spacing.l;
        final errorPadding = EdgeInsets.fromLTRB(0, 0, 0, sectionGap);
        final errorMessagePadding = EdgeInsets.only(bottom: spacing.m);
        final retryPrincipal = _manualLogin
            ? null
            : switch (state) {
                AuthenticationFailure(:final retryPrincipal) ||
                AuthenticationLogInInProgress(
                  :final retryPrincipal,
                ) => retryPrincipal,
                _ => null,
              };
        final errorText = switch (state) {
          AuthenticationFailure(retryPrincipal: != null) when _manualLogin =>
            null,
          AuthenticationFailure(:final message) => message.resolve(
            context.l10n,
          ),
          AuthenticationComplete(:final foregroundFailure) =>
            foregroundFailure?.resolve(context.l10n),
          AuthenticationCredentialStorageUnavailable() =>
            context.l10n.authCredentialStorageUnavailable,
          _ => null,
        };
        return Form(
          key: _formKey,
          child: AutofillGroup(
            onDisposeAction: AutofillContextAction.cancel,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: sizing.authFormMaxWidth),
                child: Column(
                  crossAxisAlignment: .stretch,
                  children: [
                    Padding(
                      padding: horizontalPadding,
                      child: const ServiceAdvisoryNotice.login(),
                    ),
                    Padding(
                      padding: errorPadding,
                      child: AxiSelectionArea(
                        child: Text(
                          context.l10n.authLogin,
                          style: context.textTheme.authTitle,
                        ),
                      ),
                    ),
                    Padding(
                      padding: (errorText == null || errorText.isEmpty)
                          ? EdgeInsets.zero
                          : errorMessagePadding,
                      child: errorText == null || errorText.isEmpty
                          ? const SizedBox.shrink()
                          : Semantics(
                              liveRegion: true,
                              container: true,
                              label: context.l10n.signupErrorPrefix(errorText),
                              excludeSemantics: true,
                              child: Text(
                                errorText,
                                style: context.textTheme.small.copyWith(
                                  color: context.colorScheme.destructive,
                                ),
                              ),
                            ),
                    ),
                    if (retryPrincipal != null) ...[
                      Text(
                        context.l10n.authSavedLoginFor(retryPrincipal),
                        style: context.textTheme.small,
                      ),
                      SizedBox(height: sectionGap),
                      AxiButton.primary(
                        key: loginSubmitKey,
                        widthBehavior: AxiButtonWidth.expand,
                        loading: isBusy,
                        onPressed: formEnabled && state is AuthenticationFailure
                            ? () {
                                widget.onSubmitStart?.call();
                                context
                                    .read<AuthenticationCubit>()
                                    .retrySavedLogin(state);
                              }
                            : null,
                        child: Text(context.l10n.authRetryLogin),
                      ),
                      SizedBox(height: spacing.s),
                      AxiButton.secondary(
                        widthBehavior: AxiButtonWidth.expand,
                        onPressed: formEnabled
                            ? () {
                                setState(() => _manualLogin = true);
                                widget.onEdited?.call();
                                _prefillUsername(retryPrincipal);
                              }
                            : null,
                        child: Text(context.l10n.authLoginManually),
                      ),
                    ] else ...[
                      FocusTraversalGroup(
                        policy: OrderedTraversalPolicy(
                          secondary: WidgetOrderTraversalPolicy(),
                        ),
                        child: Column(
                          crossAxisAlignment: .stretch,
                          children: [
                            FocusTraversalOrder(
                              order: const NumericFocusOrder(0),
                              child: Padding(
                                padding: horizontalPadding,
                                child: LayoutBuilder(
                                  builder: (context, constraints) => Semantics(
                                    label: context.l10n.authUsername,
                                    textField: true,
                                    child: AxiTextFormField(
                                      key: loginUsernameKey,

                                      focusNode: _usernameFocusNode,
                                      autofocus: false,
                                      autocorrect: false,
                                      maxLines: 1,
                                      textInputAction: .next,
                                      keyboardType: TextInputType.text,
                                      inputFormatters: [
                                        TextInputFormatter.withFunction(
                                          (previous, next) =>
                                              next.text.contains('@')
                                              ? previous
                                              : next,
                                        ),
                                      ],
                                      autofillHints: const [
                                        AutofillHints.username,
                                      ],
                                      label: context.l10n.authUsername,

                                      enabled: widget.enabled,
                                      readOnly: isBusy,
                                      controller: _jidTextController,
                                      onEditingComplete: isBusy ? () {} : null,
                                      onSubmitted: isBusy
                                          ? null
                                          : (_) => _passwordFocusNode
                                                .requestFocus(),
                                      trailing: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxWidth: constraints.maxWidth / 2,
                                        ),
                                        child: FocusTraversalOrder(
                                          order: const NumericFocusOrder(2),
                                          child: EndpointSuffix(
                                            server: state.server,
                                          ),
                                        ),
                                      ),
                                      validator: (text) {
                                        if (text.isEmpty) {
                                          return context
                                              .l10n
                                              .authUsernameRequired;
                                        }
                                        if (_usernameForInput(
                                              text,
                                              context
                                                  .read<AuthenticationCubit>()
                                                  .state
                                                  .config,
                                            ) ==
                                            null) {
                                          return context.l10n.jidInputInvalid;
                                        }
                                        return null;
                                      },
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              height: math.min(sectionGap, spacing.fieldGap),
                            ),
                            FocusTraversalOrder(
                              order: const NumericFocusOrder(1),
                              child: Padding(
                                padding: horizontalPadding,
                                child: PasswordInput(
                                  key: loginPasswordKey,
                                  placeholder:
                                      context.l10n.authPasswordPlaceholder,
                                  enabled: widget.enabled,
                                  readOnly: isBusy,
                                  controller: _passwordTextController,
                                  maxLength: null,
                                  confirmValidator: (value) =>
                                      _usingRememberedPrincipal ||
                                          value.isNotEmpty
                                      ? null
                                      : context.l10n.authPasswordRequired,
                                  focusNode: _passwordFocusNode,
                                  autofillHints: const [AutofillHints.password],
                                  textInputAction: .done,
                                  onSubmitted: (_) => _onPressed(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (showRecovery) ...[
                        SizedBox(height: spacing.s),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: AxiButton.ghost(
                            size: AxiButtonSize.sm,
                            padding: .symmetric(vertical: spacing.xs),
                            onPressed: formEnabled ? widget.onRecovery : null,
                            child: Text(
                              context.l10n.authForgotUsernameOrPassword,
                              style: context.textTheme.secondaryControl,
                            ),
                          ),
                        ),
                      ],
                      SizedBox(height: sectionGap),
                      Padding(
                        padding: horizontalPadding,
                        child: AxiCheckboxFormField(
                          key: _rememberMeFieldKey,
                          alignment: AlignmentDirectional.centerStart,
                          enabled: widget.enabled,
                          busy: isBusy,
                          initialValue: rememberMe,
                          inputLabel: Text(
                            context.l10n.authRememberMeLabel,
                            style: context.textTheme.secondaryControl,
                          ),
                          onChanged: (value) async {
                            setState(() {
                              rememberMe = value;
                            });
                            await context
                                .read<AuthenticationCubit>()
                                .persistRememberMeChoice(rememberMe);
                          },
                        ),
                      ),
                      SizedBox(height: spacing.s),
                      Padding(
                        padding: horizontalPadding,
                        child: AxiAnimatedSize(
                          duration: baseAnimationDuration,
                          curve: Curves.easeInOut,
                          alignment: Alignment.centerLeft,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            widthFactor: 1,
                            child: AxiButton.primary(
                              key: loginSubmitKey,
                              size: AxiButtonSize.regular,
                              widthBehavior: AxiButtonWidth.expand,
                              loading: isBusy,
                              onPressed: formEnabled ? _onPressed : null,
                              child: Text(context.l10n.authLogin),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
