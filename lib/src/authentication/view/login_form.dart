// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';

import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/authentication/view/endpoint_config_sheet.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/service_advisory/view/service_advisory_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class LoginForm extends StatefulWidget {
  const LoginForm({
    super.key,
    this.onSubmitStart,
    this.onTargetChanged,
    this.onRecovery,
    this.busy = false,
    this.enabled = true,
  });

  final VoidCallback? onSubmitStart;
  final ValueChanged<EndpointConfig?>? onTargetChanged;
  final VoidCallback? onRecovery;
  final bool busy;
  final bool enabled;

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  static final _loginLocalPartPattern = RegExp(r'^[a-zA-Z0-9._-]+$');

  final _formKey = GlobalKey<FormState>();
  final _usernameFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  late TextEditingController _jidTextController;
  late TextEditingController _passwordTextController;
  final _rememberMeFieldKey = GlobalKey<FormFieldState<bool>>();

  bool rememberMe = true;

  @override
  void initState() {
    super.initState();
    _jidTextController = TextEditingController();
    _jidTextController.addListener(_notifyTargetChanged);
    _passwordTextController = TextEditingController();
    _restoreRememberMePreference();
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

  void _notifyTargetChanged() {
    final endpointConfig = context.read<AuthenticationCubit>().state.config;
    final normalized = normalizeAddress(_jidTextController.text);
    final effectiveConfig = normalized == null || !normalized.contains('@')
        ? endpointConfig
        : _loginTargetForInput(
            _jidTextController.text,
            endpointConfig,
          )?.endpointConfig;
    widget.onTargetChanged?.call(effectiveConfig);
  }

  @override
  void dispose() {
    _usernameFocusNode.dispose();
    _passwordFocusNode.dispose();
    _jidTextController.removeListener(_notifyTargetChanged);
    _jidTextController.dispose();
    _passwordTextController.dispose();
    super.dispose();
  }

  void _onPressed() {
    final formState = _formKey.currentState;
    if (formState == null || !formState.validateAndFocus()) {
      return;
    }
    widget.onSubmitStart?.call();
    final loginTarget = _loginTargetForInput(
      _jidTextController.value.text,
      context.read<AuthenticationCubit>().state.config,
    );
    if (loginTarget == null) {
      return;
    }
    if (loginTarget.fullAddress) {
      _jidTextController.removeListener(_notifyTargetChanged);
      _jidTextController.value = TextEditingValue(
        text: loginTarget.username,
        selection: TextSelection.collapsed(offset: loginTarget.username.length),
      );
      _jidTextController.addListener(_notifyTargetChanged);
    }
    widget.onTargetChanged?.call(loginTarget.endpointConfig);
    context.read<AuthenticationCubit>().login(
      username: loginTarget.username,
      password: _passwordTextController.value.text,
      rememberMe: rememberMe,
      endpointConfigOverride: loginTarget.endpointConfig,
    );
  }

  ({String username, EndpointConfig endpointConfig, bool fullAddress})?
  _loginTargetForInput(String value, EndpointConfig endpointConfig) {
    final normalized = normalizeAddress(value);
    if (normalized == null) {
      return null;
    }
    if (!normalized.contains('@')) {
      if (!_loginLocalPartPattern.hasMatch(normalized) ||
          validatedAccountAddress('$normalized@${endpointConfig.domain}') ==
              null) {
        return null;
      }
      return (
        username: normalized,
        endpointConfig: endpointConfig,
        fullAddress: false,
      );
    }
    final bare = validatedBareAddress(normalized);
    if (validatedAccountAddress(bare) == null) {
      return null;
    }
    final localPart = addressLocalPart(bare);
    final domainPart = addressDomainPart(bare);
    if (localPart == null ||
        domainPart == null ||
        !_loginLocalPartPattern.hasMatch(localPart)) {
      return null;
    }
    return (
      username: localPart,
      endpointConfig: _endpointConfigForAutofilledDomain(
        endpointConfig,
        domainPart,
      ),
      fullAddress: true,
    );
  }

  EndpointConfig _endpointConfigForAutofilledDomain(
    EndpointConfig endpointConfig,
    String domain,
  ) {
    final normalizedDomain = domain.trim();
    if (normalizedDomain.toLowerCase() ==
        endpointConfig.domain.trim().toLowerCase()) {
      return endpointConfig;
    }
    return endpointConfig.copyWith(
      domain: normalizedDomain,
      imapHost: null,
      smtpHost: null,
      imapPort: EndpointConfig.defaultImapPort,
      smtpPort: EndpointConfig.defaultSmtpPort,
      apiPort: EndpointConfig.defaultApiPort,
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthenticationCubit, AuthenticationState>(
      listenWhen: (previous, current) => previous.config != current.config,
      listener: (context, state) => _notifyTargetChanged(),
      builder: (context, state) {
        final loading =
            state is AuthenticationInProgress &&
                state is! AuthenticationSessionEnding ||
            state is AuthenticationComplete;
        final isBusy = widget.busy || loading;
        final formEnabled = widget.enabled && !isBusy;
        final showRecovery =
            context.designMode.isRefined &&
            state.config.isAxiImDomain &&
            widget.onRecovery != null;
        final spacing = context.spacing;
        final sizing = context.sizing;
        final horizontalPadding = context.designMode.isRefined
            ? EdgeInsets.zero
            : EdgeInsets.symmetric(horizontal: spacing.s);
        final errorPadding = EdgeInsets.fromLTRB(
          context.designMode.isRefined ? 0 : spacing.s,
          context.designMode.isRefined ? 0 : spacing.m,
          context.designMode.isRefined ? 0 : spacing.s,
          context.designMode.isRefined ? spacing.l : spacing.s,
        );
        final errorMessagePadding = context.designMode.isRefined
            ? EdgeInsets.only(bottom: spacing.m)
            : EdgeInsets.fromLTRB(spacing.s, spacing.s, spacing.s, spacing.m);
        final errorText = switch (state) {
          AuthenticationFailure(:final message) => message.resolve(
            context.l10n,
          ),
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
                constraints: BoxConstraints(
                  maxWidth: context.designMode.isExperimental
                      ? sizing.authExperimentalFormMaxWidth
                      : context.designMode.isRefined
                      ? sizing.authFormMaxWidth
                      : sizing.dialogMaxWidth,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: horizontalPadding,
                      child: const ServiceAdvisoryNotice.login(),
                    ),
                    Padding(
                      padding: errorPadding,
                      child: Text(
                        context.l10n.authLogin,
                        style: context.designMode.isRefined
                            ? context.textTheme.authTitle
                            : context.pageTitleTextStyle,
                      ),
                    ),
                    Padding(
                      padding:
                          context.designMode.isRefined &&
                              (errorText == null || errorText.isEmpty)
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
                    Padding(
                      padding: horizontalPadding,
                      child: LayoutBuilder(
                        builder: (context, constraints) =>
                            ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _jidTextController,
                              builder: (context, value, _) => Semantics(
                                label: context.l10n.authUsername,
                                textField: true,
                                child: AxiTextFormField(
                                  key: loginUsernameKey,
                                  variant: context.designMode.isRefined
                                      ? AxiInputVariant.outlined
                                      : AxiInputVariant.ghost,
                                  focusNode: _usernameFocusNode,
                                  autofocus: false,
                                  autocorrect: false,
                                  maxLines: 1,
                                  textInputAction: TextInputAction.next,
                                  keyboardType: TextInputType.emailAddress,
                                  autofillHints: const [AutofillHints.username],
                                  label: context.l10n.authUsername,
                                  placeholder: context.designMode.isRefined
                                      ? null
                                      : Text(context.l10n.authUsername),
                                  enabled: widget.enabled,
                                  readOnly: isBusy,
                                  controller: _jidTextController,
                                  onEditingComplete: isBusy ? () {} : null,
                                  onSubmitted: isBusy
                                      ? null
                                      : (_) =>
                                            _passwordFocusNode.requestFocus(),
                                  trailing:
                                      context.designMode.isRefined &&
                                          value.text.contains('@')
                                      ? null
                                      : ConstrainedBox(
                                          constraints: BoxConstraints(
                                            maxWidth: constraints.maxWidth / 2,
                                          ),
                                          child: EndpointSuffix(
                                            server: state.server,
                                          ),
                                        ),
                                  validator: (text) {
                                    if (text.isEmpty) {
                                      return context.l10n.authUsernameRequired;
                                    }
                                    if (_loginTargetForInput(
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
                      height: context.designMode.isRefined
                          ? spacing.fieldGap
                          : spacing.s,
                    ),
                    Padding(
                      padding: horizontalPadding,
                      child: PasswordInput(
                        key: loginPasswordKey,
                        enabled: widget.enabled,
                        readOnly: isBusy,
                        controller: _passwordTextController,
                        maxLength: null,
                        focusNode: _passwordFocusNode,
                        autofillHints: const [AutofillHints.password],
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _onPressed(),
                      ),
                    ),
                    if (showRecovery) ...[
                      SizedBox(height: spacing.s),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: AxiButton.ghost(
                          size: AxiButtonSize.sm,
                          padding: EdgeInsets.symmetric(vertical: spacing.xs),
                          onPressed: formEnabled ? widget.onRecovery : null,
                          child: Text(
                            context.l10n.authForgotUsernameOrPassword,
                            style: context.textTheme.secondaryControl,
                          ),
                        ),
                      ),
                    ],
                    SizedBox(
                      height: context.designMode.isRefined
                          ? spacing.l
                          : spacing.m,
                    ),
                    Padding(
                      padding: horizontalPadding,
                      child: AxiCheckboxFormField(
                        key: _rememberMeFieldKey,
                        alignment: context.designMode.isRefined
                            ? AlignmentDirectional.centerStart
                            : null,
                        enabled: widget.enabled,
                        busy: isBusy,
                        initialValue: rememberMe,
                        inputLabel: Text(
                          context.l10n.authRememberMeLabel,
                          style: context.designMode.isRefined
                              ? context.textTheme.secondaryControl
                              : null,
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
                    SizedBox(
                      height: context.designMode.isRefined
                          ? spacing.s
                          : spacing.l,
                    ),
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
                            widthBehavior: context.designMode.isRefined
                                ? AxiButtonWidth.expand
                                : AxiButtonWidth.fit,
                            loading: isBusy,
                            onPressed: formEnabled ? _onPressed : null,
                            child: Text(context.l10n.authLogin),
                          ),
                        ),
                      ),
                    ),
                    if (!context.designMode.isRefined)
                      SizedBox(height: spacing.m),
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
