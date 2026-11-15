// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/authentication/password_safety.dart';
import 'package:axichat/src/authentication/view/terms_checkbox.dart';
import 'package:axichat/src/authentication/view/endpoint_config_sheet.dart';
import 'package:axichat/src/authentication/view/password_safety_widgets.dart';
import 'package:axichat/src/avatar/bloc/signup_avatar_cubit.dart';
import 'package:axichat/src/avatar/view/signup_avatar_editor_panel.dart';
import 'package:axichat/src/avatar/view/signup_avatar_selector.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/authentication_validation.dart';
import 'package:axichat/src/common/generate_random.dart';
import 'package:axichat/src/common/media_decode_safety.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class SignupForm extends StatefulWidget {
  const SignupForm({
    super.key,
    this.onSubmitStart,
    this.busy = false,
    this.enabled = true,
    this.visible = true,
  });

  final VoidCallback? onSubmitStart;
  final bool busy;
  final bool enabled;
  final bool visible;

  @override
  State<SignupForm> createState() => _SignupFormState();
}

enum _CaptchaLoadState { idle, loading, ready, failed }

class _SignupFormState extends State<SignupForm>
    with AutomaticKeepAliveClientMixin {
  static const Size _captchaFrameSize = Size(180, 70);

  final _usernameFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  final _password2FocusNode = FocusNode();
  final _passwordRiskFocusNode = FocusNode();
  final _captchaFocusNode = FocusNode();
  late TextEditingController _jidTextController;
  late TextEditingController _passwordTextController;
  late TextEditingController _password2TextController;
  late TextEditingController _captchaTextController;
  final _rememberMeFieldKey = GlobalKey<FormFieldState<bool>>();

  final _formKeys = [
    GlobalKey<FormState>(),
    GlobalKey<FormState>(),
    GlobalKey<FormState>(),
  ];

  bool rememberMe = true;
  AuthPasswordRisk? _acknowledgedPasswordRisk;
  PasswordBreachCheckResult? _breachCheckResult;
  String? _lastBreachCheckedPassword;
  bool _pwnedCheckInProgress = false;
  bool _showPasswordRiskPrompt = false;
  bool _showPasswordRiskError = false;
  String _lastPasswordValue = '';
  bool _passwordWasSkipped = false;
  int _passwordRiskResetTick = 0;
  _CaptchaLoadState _captchaLoadState = _CaptchaLoadState.idle;
  String? _captchaSrcUrl;
  int _captchaAutoRetryAttempts = 0;
  int _captchaRequestSerial = 0;
  String? _lastCaptchaServer;
  EndpointConfig? _signupEndpointConfig;
  bool _showAvatarEditor = false;

  var _currentIndex = 0;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _jidTextController = TextEditingController()
      ..addListener(_handleFieldProgressChanged);
    _passwordTextController = TextEditingController()
      ..addListener(_handleFieldProgressChanged);
    _password2TextController = TextEditingController()
      ..addListener(_handleFieldProgressChanged);
    _captchaTextController = TextEditingController()
      ..addListener(_handleFieldProgressChanged);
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

  @override
  void dispose() {
    _usernameFocusNode.dispose();
    _passwordFocusNode.dispose();
    _password2FocusNode.dispose();
    _passwordRiskFocusNode.dispose();
    _captchaFocusNode.dispose();
    _jidTextController
      ..removeListener(_handleFieldProgressChanged)
      ..dispose();
    _passwordTextController
      ..removeListener(_handleFieldProgressChanged)
      ..dispose();
    _password2TextController
      ..removeListener(_handleFieldProgressChanged)
      ..dispose();
    _captchaTextController
      ..removeListener(_handleFieldProgressChanged)
      ..dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context.read<SignupAvatarCubit>().setCarouselAutoplayEnabled(
      !context.reduceOrnamentalMotion,
    );
    context.read<SignupAvatarCubit>().setVisible(
      widget.visible,
      context.colorScheme,
    );
    if (!_signupEndpointConfigured) {
      _clearCaptcha();
      return;
    }
    if (_captchaLoadState != _CaptchaLoadState.idle) {
      return;
    }
    _reloadCaptcha();
  }

  void _handleFieldProgressChanged() {
    if (!mounted) return;
    final password = _passwordTextController.text;
    if (_lastPasswordValue != password) {
      _lastPasswordValue = password;
      if (_passwordWasSkipped) {
        _passwordWasSkipped = false;
      }
      _showPasswordRiskPrompt = false;
      _showPasswordRiskError = false;
      _acknowledgedPasswordRisk = null;
      _passwordRiskResetTick++;
      if (_lastBreachCheckedPassword != password) {
        _breachCheckResult = null;
        _lastBreachCheckedPassword = null;
      }
    }
    setState(() {});
  }

  @override
  void didUpdateWidget(covariant SignupForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visible != widget.visible) {
      context.read<SignupAvatarCubit>().setVisible(
        widget.visible,
        context.colorScheme,
      );
    }
  }

  String? _avatarErrorText(
    SignupAvatarState avatarState,
    AppLocalizations l10n,
  ) {
    final errorType = avatarState.errorType;
    if (errorType == null) {
      return null;
    }
    return errorType.resolve(
      l10n,
      hasSourceBytes: avatarState.avatar?.sourceBytes != null,
      maxKilobytes: avatarState.errorMaxKilobytes,
      fallbackMaxKilobytes: SignupAvatarCubit.avatarMaxKilobytes,
    );
  }

  void _onPressed(BuildContext context) {
    if (context.read<SignupAvatarCubit>().state.processing) return;
    if (!_signupEndpointConfigured) {
      _goToSignupStep(0);
      setState(() {
        _errorText = context.l10n.signupCustomEndpointRequired;
      });
      return;
    }
    final signupEndpointConfig = _resolvedSignupEndpointConfig;
    if (signupEndpointConfig == null) {
      return;
    }
    final captchaSrc = _captchaSrcUrl?.trim() ?? '';
    if (!context.mounted ||
        _formKeys.last.currentState?.validateAndFocus() == false) {
      return;
    }
    final captchaId = _resolveCaptchaId(captchaSrc);
    if (captchaId == null) {
      setState(() {
        _errorText = context.l10n.signupCaptchaErrorMessage;
      });
      return;
    }
    context.read<SignupAvatarCubit>().pauseCarousel();
    final avatarPayload = context
        .read<SignupAvatarCubit>()
        .selectedAvatarPayload();
    context.read<SettingsCubit>().updateEndpointConfig(signupEndpointConfig);
    widget.onSubmitStart?.call();
    final effectiveRememberMe = _passwordWasSkipped ? true : rememberMe;
    context.read<AuthenticationCubit>().signup(
      endpointConfigOverride: signupEndpointConfig,
      username: _jidTextController.value.text,
      password: _passwordTextController.value.text,
      confirmPassword: _password2TextController.value.text,
      captchaID: captchaId,
      captcha: _captchaTextController.value.text,
      rememberMe: effectiveRememberMe,
      passwordWasSkipped: _passwordWasSkipped,
      welcomeTitle: context.l10n.authSignupWelcomeTitle,
      welcomeBody: context.l10n.authSignupWelcomeMessage,
      avatar: avatarPayload,
    );
  }

  String? _resolveCaptchaId(String src) {
    final trimmed = src.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    try {
      final uri = Uri.parse(trimmed);
      final segments = uri.pathSegments;
      final captchaIndex = segments.indexOf('captcha');
      if (captchaIndex == -1 || captchaIndex + 1 >= segments.length) {
        return null;
      }
      final id = segments[captchaIndex + 1].trim();
      return id.isEmpty ? null : id;
    } on FormatException {
      return null;
    }
  }

  Future<String> _loadCaptchaSrc() async {
    if (!_signupEndpointConfigured) {
      return '';
    }
    final signupEndpointConfig = _resolvedSignupEndpointConfig;
    if (!mounted || signupEndpointConfig == null) {
      return '';
    }
    _lastCaptchaServer = signupEndpointConfig.domain;
    return context.read<AuthenticationCubit>().fetchCaptchaSrcWithRetry(
      config: signupEndpointConfig,
    );
  }

  void _clearCaptcha() {
    _captchaRequestSerial++;
    _captchaTextController.clear();
    _captchaLoadState = _CaptchaLoadState.idle;
    _captchaSrcUrl = null;
    _captchaAutoRetryAttempts = 0;
  }

  void _reloadCaptcha() {
    if (!_signupEndpointConfigured) {
      _clearCaptcha();
      if (mounted) {
        setState(() {});
      }
      return;
    }
    _captchaTextController.clear();
    unawaited(_startCaptchaLoad(resetAutoRetry: true));
  }

  void _handleSignupEndpointChanged(EndpointConfig config) {
    setState(() {
      _signupEndpointConfig = config;
      _errorText = null;
    });
    _reloadCaptcha();
  }

  EndpointConfig? get _resolvedSignupEndpointConfig {
    final config = _signupEndpointConfig;
    if (config == null ||
        config.domain.trim().isEmpty ||
        config.requiresCustomSignupEndpoint) {
      return null;
    }
    return config;
  }

  Future<void> _startCaptchaLoad({required bool resetAutoRetry}) async {
    final requestSerial = ++_captchaRequestSerial;
    if (resetAutoRetry) {
      _captchaAutoRetryAttempts = 0;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _captchaLoadState = _CaptchaLoadState.loading;
      _captchaSrcUrl = null;
    });
    final src = await _loadCaptchaSrc();
    if (!mounted || requestSerial != _captchaRequestSerial) {
      return;
    }
    final resolvedSrc = src.trim();
    if (resolvedSrc.isEmpty) {
      await _handleCaptchaLoadFailure(requestSerial: requestSerial);
      return;
    }
    setState(() {
      _captchaLoadState = _CaptchaLoadState.loading;
      _captchaSrcUrl = resolvedSrc;
    });
  }

  Future<void> _handleCaptchaLoadFailure({int? requestSerial}) async {
    if (!mounted) {
      return;
    }
    if (requestSerial != null && requestSerial != _captchaRequestSerial) {
      return;
    }
    if (_captchaAutoRetryAttempts == 0) {
      _captchaAutoRetryAttempts = 1;
      await _startCaptchaLoad(resetAutoRetry: false);
      return;
    }
    setState(() {
      _captchaLoadState = _CaptchaLoadState.failed;
      _captchaSrcUrl = null;
    });
  }

  void _markCaptchaImageLoaded(String loadedUrl) {
    if (!mounted ||
        _captchaLoadState == _CaptchaLoadState.ready ||
        _captchaSrcUrl != loadedUrl) {
      return;
    }
    setState(() {
      _captchaLoadState = _CaptchaLoadState.ready;
    });
  }

  void _handleCaptchaImageError(String failingUrl) {
    if (!mounted || _captchaSrcUrl != failingUrl) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _captchaSrcUrl != failingUrl) {
        return;
      }
      unawaited(_handleCaptchaLoadFailure());
    });
  }

  void _openAvatarEditor() {
    if (context.read<SignupAvatarCubit>().state.processing) return;
    setState(() {
      _showAvatarEditor = true;
    });
  }

  String get _currentStepLabel {
    switch (_currentIndex) {
      case 0:
        return context.l10n.signupStepUsername;
      case 1:
        return context.l10n.signupStepPassword;
      case 2:
        return context.l10n.signupStepCaptcha;
      default:
        return context.l10n.signupStepSetup;
    }
  }

  AuthPasswordAssessment get _passwordAssessment =>
      assessAuthPassword(_passwordTextController.text);

  bool get _usesStrictPasswordPolicy =>
      _resolvedSignupEndpointConfig?.isAxiImDomain ?? false;

  PasswordBreachCheckResult? get _currentBreachCheckResult =>
      _lastBreachCheckedPassword == _passwordTextController.text
      ? _breachCheckResult
      : null;

  AuthPasswordRisk? get _visiblePasswordRisk {
    if (!_usesStrictPasswordPolicy) {
      return null;
    }
    return authPasswordRiskForHostedPolicy(
      assessment: _passwordAssessment,
      breachCheckResult: _currentBreachCheckResult,
    );
  }

  bool get _passwordRiskAcknowledged =>
      _acknowledgedPasswordRisk != null &&
      _acknowledgedPasswordRisk == _visiblePasswordRisk;

  bool get _isUsernameValid => signupUsernameIsValid(_jidTextController.text);

  bool get _passwordWithinBounds =>
      _passwordTextController.text.isNotEmpty &&
      _passwordTextController.text.length <= passwordMaxLength;

  bool get _passwordsMatch =>
      _password2TextController.text.isNotEmpty &&
      _password2TextController.text == _passwordTextController.text;

  bool get _arePasswordsValid => _passwordWithinBounds && _passwordsMatch;

  bool get _captchaComplete => _captchaTextController.text.trim().isNotEmpty;

  bool get _signupEndpointConfigured {
    final config = _signupEndpointConfig;
    return config != null &&
        config.domain.trim().isNotEmpty &&
        !config.requiresCustomSignupEndpoint;
  }

  AuthPasswordRisk? get _visibleSignupPasswordRisk {
    if (!_showPasswordRiskPrompt) {
      return null;
    }
    return _visiblePasswordRisk;
  }

  int get _completedStepCount => [
    _isUsernameValid,
    _arePasswordsValid,
    _captchaComplete,
  ].where((complete) => complete).length;

  double get _progressValue => _completedStepCount / _formKeys.length;

  Future<void> _handleContinuePressed(BuildContext context) async {
    if (context.read<SignupAvatarCubit>().state.processing) return;
    final formState = _formKeys[_currentIndex].currentState;
    if (formState?.validateAndFocus() == false) {
      return;
    }
    if (_currentIndex == 1) {
      await _advanceFromPasswordStep(context);
      return;
    }
    _goToNextSignupStep();
  }

  Future<void> _advanceFromPasswordStep(BuildContext context) async {
    final focusScope = FocusScope.of(context);
    final origin = focusScope.focusedControlInTree;
    final passwordSnapshot = _passwordTextController.text;
    if (!_usesStrictPasswordPolicy) {
      _goToNextSignupStep(
        requestFocus: focusScope.focusedControlInTree == origin,
      );
      return;
    }

    if (_currentBreachCheckResult == null) {
      setState(() {
        _pwnedCheckInProgress = true;
      });
      final breachCheckResult = await context
          .read<AuthenticationCubit>()
          .checkPasswordBreach(password: passwordSnapshot);
      if (!mounted) return;
      final currentPassword = _passwordTextController.text;
      if (currentPassword != passwordSnapshot) {
        setState(() {
          _pwnedCheckInProgress = false;
        });
        return;
      }
      setState(() {
        _pwnedCheckInProgress = false;
        _breachCheckResult = breachCheckResult;
        _lastBreachCheckedPassword = passwordSnapshot;
      });
    }
    final currentRisk = _visiblePasswordRisk;
    if (currentRisk != null && !_passwordRiskAcknowledged) {
      setState(() {
        _showPasswordRiskPrompt = true;
        _showPasswordRiskError = true;
      });
      if (origin != null && focusScope.focusedControlInTree == origin) {
        _passwordRiskFocusNode.requestFocus();
      }
      return;
    }
    _goToNextSignupStep(
      requestFocus: focusScope.focusedControlInTree == origin,
    );
  }

  Future<void> _handleSkipPasswordPressed(BuildContext context) async {
    final approved = await confirm(
      context,
      title: context.l10n.signupSkipPasswordConfirmTitle,
      message: context.l10n.signupSkipPasswordConfirmMessage,
      confirmLabel: context.l10n.signupSkipPasswordConfirmAction,
      cancelLabel: context.l10n.commonGoBack,
      destructiveConfirm: true,
    );
    if (!context.mounted || approved != true) {
      return;
    }
    final generatedPassword = generateRandomString(length: 32);
    _passwordTextController.text = generatedPassword;
    _password2TextController.text = generatedPassword;
    setState(() {
      _passwordWasSkipped = true;
      rememberMe = true;
      _acknowledgedPasswordRisk = null;
      _breachCheckResult = null;
      _lastBreachCheckedPassword = null;
      _showPasswordRiskPrompt = false;
      _showPasswordRiskError = false;
      _passwordRiskResetTick++;
    });
    _rememberMeFieldKey.currentState?.didChange(true);
    _goToNextSignupStep();
  }

  void _goToNextSignupStep({bool requestFocus = true}) {
    _goToSignupStep(_currentIndex + 1, requestFocus: requestFocus);
  }

  void _goToPreviousSignupStep() {
    _goToSignupStep(_currentIndex - 1);
  }

  void _goToSignupStep(int stepIndex, {bool requestFocus = true}) {
    if (!mounted) return;
    final nextIndex = stepIndex.clamp(0, _formKeys.length - 1).toInt();
    if (nextIndex == _currentIndex) return;
    final focusNode = switch (nextIndex) {
      0 => _usernameFocusNode,
      1 => _passwordFocusNode,
      2 => _captchaFocusNode,
      _ => null,
    };
    setState(() {
      _currentIndex = nextIndex;
      _errorText = null;
      _showPasswordRiskError = false;
    });
    if (requestFocus) focusNode?.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return BlocConsumer<AuthenticationCubit, AuthenticationState>(
      // listenWhen: (previous, current) => current is AuthenticationSignupFailure && previous is!AuthenticationSignupFailure,
      listener: (context, state) {
        final selectedSignupServer = _signupEndpointConfig?.domain;
        if (selectedSignupServer != null &&
            _lastCaptchaServer != selectedSignupServer) {
          _lastCaptchaServer = selectedSignupServer;
          _reloadCaptcha();
        }
        if (state case AuthenticationComplete(
          foregroundFailure: final failure?,
        )) {
          setState(() {
            _errorText = failure.resolve(context.l10n);
          });
        }
        if (state is AuthenticationSignupFailure) {
          if (!_signupEndpointConfigured) {
            _clearCaptcha();
          } else {
            _reloadCaptcha();
          }
          setState(() {
            _errorText = state.message.resolve(context.l10n);
          });
        }
      },
      builder: (context, state) {
        return BlocBuilder<SignupAvatarCubit, SignupAvatarState>(
          builder: (context, avatarState) {
            final avatarErrorText = _avatarErrorText(avatarState, context.l10n);
            final loading = _isLoadingForState(state);
            final isBusy = widget.busy || loading;
            final formEnabled = widget.enabled && !isBusy;
            final cleanupBlocked =
                state is AuthenticationSignupFailure && state.isCleanupBlocked;
            final spacing = context.spacing;
            final sizing = context.sizing;
            final horizontalPadding = EdgeInsets.symmetric(
              horizontal: context.designMode.isRefined ? 0 : spacing.s,
            );
            final errorPadding = EdgeInsets.fromLTRB(
              context.designMode.isRefined ? 0 : spacing.s,
              spacing.m,
              context.designMode.isRefined ? 0 : spacing.s,
              spacing.s,
            );
            final globalErrorPadding = context.designMode.isRefined
                ? EdgeInsets.only(top: spacing.s, bottom: spacing.m)
                : EdgeInsets.fromLTRB(
                    spacing.s,
                    spacing.s,
                    spacing.s,
                    spacing.m,
                  );
            final fieldSpacing = EdgeInsets.symmetric(vertical: spacing.s);
            final captchaWidth = _captchaFrameSize.width;
            final captchaHeight = _captchaFrameSize.height;
            final errorText = _errorText?.trim();
            if (!_signupEndpointConfigured) {
              return _SignupServerSelection(
                config: _signupEndpointConfig,
                onChanged: _handleSignupEndpointChanged,
              );
            }
            final destructiveTextStyle = context.textTheme.small.copyWith(
              color: context.colorScheme.destructive,
            );
            final avatarSelector = SignupAvatarSelector(
              bytes: avatarState.displayedBytes,
              username: _jidTextController.text,
              processing: avatarState.processing,
              showRotationTimer: avatarState.carouselRunning,
              rotationStartedAt: avatarState.carouselStartedAt,
              rotationDuration: SignupAvatarCubit.avatarCarouselInterval,
              onTap: _openAvatarEditor,
            );
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: context.designMode.isRefined
                      ? sizing.authFormMaxWidth
                      : sizing.dialogMaxWidth,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (context.designMode.isRefined)
                      AxiSelectionArea(
                        child: Text(
                          context.l10n.signupTitle,
                          style: context.textTheme.authTitle,
                        ),
                      ),
                    Padding(
                      padding: errorPadding,
                      child: _SignupProgressMeter(
                        progressValue: _progressValue,
                        currentStepIndex: _currentIndex,
                        totalSteps: _formKeys.length,
                        currentStepLabel: _currentStepLabel,
                      ),
                    ),
                    if (!context.designMode.isRefined)
                      Padding(
                        padding: horizontalPadding,
                        child: AxiSelectionArea(
                          child: Text(
                            context.l10n.signupTitle,
                            style: context.pageTitleTextStyle,
                          ),
                        ),
                      ),
                    Padding(
                      padding:
                          context.designMode.isRefined &&
                              (errorText == null || errorText.isEmpty)
                          ? EdgeInsets.zero
                          : globalErrorPadding,
                      child: AnimatedSwitcher(
                        duration: baseAnimationDuration,
                        child: (errorText?.isNotEmpty ?? false)
                            ? Semantics(
                                liveRegion: true,
                                container: true,
                                label: context.l10n.signupErrorPrefix(
                                  errorText ?? '',
                                ),
                                child: Align(
                                  alignment: context.designMode.isRefined
                                      ? AlignmentDirectional.centerStart
                                      : Alignment.center,
                                  child: Text(
                                    errorText ?? '',
                                    key: const ValueKey(
                                      'signup-global-error-text',
                                    ),
                                    style: destructiveTextStyle,
                                  ),
                                ),
                              )
                            : const SizedBox(
                                key: ValueKey('signup-global-error-empty'),
                              ),
                      ),
                    ),
                    Padding(
                      padding: horizontalPadding,
                      child: AxiAnimatedSize(
                        duration: baseAnimationDuration,
                        curve: Curves.easeIn,
                        child: AutofillGroup(
                          onDisposeAction: AutofillContextAction.cancel,
                          child: AnimatedSwitcher(
                            duration: baseAnimationDuration,
                            switchInCurve: Curves.easeIn,
                            switchOutCurve: Curves.easeOut,
                            transitionBuilder:
                                AnimatedSwitcher.defaultTransitionBuilder,
                            child: [
                              Form(
                                key: _formKeys[0],
                                child: Padding(
                                  padding: fieldSpacing,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    spacing: spacing.s,
                                    children: [
                                      LayoutBuilder(
                                        builder: (context, constraints) {
                                          final usernamePainter = TextPainter(
                                            text: TextSpan(
                                              text: context.l10n.authUsername,
                                              style: context.textTheme.muted,
                                            ),
                                            textDirection: Directionality.of(
                                              context,
                                            ),
                                            textScaler: MediaQuery.textScalerOf(
                                              context,
                                            ),
                                          )..layout();
                                          final minimumFieldWidth =
                                              (usernamePainter.width +
                                                  spacing.m * 2 +
                                                  spacing.s) *
                                              2;
                                          usernamePainter.dispose();
                                          final fieldWidth = math.min(
                                            constraints.maxWidth,
                                            math.max(
                                              minimumFieldWidth,
                                              constraints.maxWidth -
                                                  sizing.iconButtonTapTarget -
                                                  spacing.s,
                                            ),
                                          );
                                          return Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              if (context
                                                  .designMode
                                                  .isRefined) ...[
                                                Row(
                                                  children: [
                                                    SizedBox(
                                                      width: sizing
                                                          .iconButtonTapTarget,
                                                    ),
                                                    SizedBox(width: spacing.s),
                                                    Expanded(
                                                      child: Text(
                                                        context
                                                            .l10n
                                                            .authUsername,
                                                        style: context
                                                            .textTheme
                                                            .fieldLabel,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                SizedBox(
                                                  height: spacing.labelGap,
                                                ),
                                              ],
                                              Wrap(
                                                spacing: spacing.s,
                                                runSpacing: spacing.s,
                                                children: [
                                                  avatarSelector,
                                                  SizedBox(
                                                    width: fieldWidth,
                                                    child: AxiTextFormField(
                                                      variant:
                                                          context
                                                              .designMode
                                                              .isRefined
                                                          ? AxiInputVariant
                                                                .outlined
                                                          : AxiInputVariant
                                                                .ghost,
                                                      autocorrect: false,
                                                      maxLines: 1,
                                                      keyboardType:
                                                          TextInputType.name,
                                                      autofillHints: const [
                                                        AutofillHints
                                                            .newUsername,
                                                      ],
                                                      description: Padding(
                                                        padding:
                                                            context
                                                                .designMode
                                                                .isRefined
                                                            ? EdgeInsets.zero
                                                            : EdgeInsets.symmetric(
                                                                horizontal:
                                                                    spacing.xs,
                                                              ),
                                                        child:
                                                            _signupEndpointConfigured
                                                            ? Text(
                                                                context
                                                                    .l10n
                                                                    .authUsernameCaseInsensitive,
                                                              )
                                                            : SignupRegisterLink(
                                                                suffix: context
                                                                    .l10n
                                                                    .signupRegisterFormSuffix,
                                                              ),
                                                      ),
                                                      label:
                                                          context
                                                              .designMode
                                                              .isRefined
                                                          ? null
                                                          : context
                                                                .l10n
                                                                .authUsername,
                                                      semanticsLabel: context
                                                          .l10n
                                                          .authUsername,
                                                      placeholder:
                                                          context
                                                              .designMode
                                                              .isRefined
                                                          ? null
                                                          : Text(
                                                              context
                                                                  .l10n
                                                                  .authUsername,
                                                            ),
                                                      enabled: widget.enabled,
                                                      readOnly: isBusy,
                                                      controller:
                                                          _jidTextController,
                                                      focusNode:
                                                          _usernameFocusNode,
                                                      autofocus: false,
                                                      textInputAction:
                                                          TextInputAction.next,
                                                      onEditingComplete: isBusy
                                                          ? () {}
                                                          : () => unawaited(
                                                              _handleContinuePressed(
                                                                context,
                                                              ),
                                                            ),
                                                      trailing: ConstrainedBox(
                                                        constraints:
                                                            BoxConstraints(
                                                              maxWidth:
                                                                  fieldWidth /
                                                                  2,
                                                            ),
                                                        child: SignupEndpointSuffix(
                                                          config:
                                                              _signupEndpointConfig,
                                                          onChanged: (config) =>
                                                              _handleSignupEndpointChanged(
                                                                config,
                                                              ),
                                                        ),
                                                      ),
                                                      validator: (text) {
                                                        if (!_signupEndpointConfigured) {
                                                          return context
                                                              .l10n
                                                              .signupCustomEndpointRequired;
                                                        }
                                                        if (text.isEmpty) {
                                                          return context
                                                              .l10n
                                                              .authUsernameRequired;
                                                        }
                                                        if (!signupUsernameIsValid(
                                                          text,
                                                        )) {
                                                          return context
                                                              .l10n
                                                              .authUsernameRules;
                                                        }
                                                        return null;
                                                      },
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          );
                                        },
                                      ),
                                      if (avatarErrorText != null)
                                        Text(
                                          avatarErrorText,
                                          style: destructiveTextStyle,
                                        ),
                                      if (_showAvatarEditor)
                                        Padding(
                                          padding: EdgeInsets.only(
                                            top: spacing.s,
                                          ),
                                          child: Center(
                                            child: ConstrainedBox(
                                              constraints: BoxConstraints(
                                                maxWidth: math.min(
                                                  MediaQuery.sizeOf(
                                                    context,
                                                  ).width,
                                                  sizing.dialogMaxWidth,
                                                ),
                                              ),
                                              child: Stack(
                                                children: [
                                                  SignupAvatarEditorPanel(
                                                    processing:
                                                        avatarState.processing,
                                                    mode:
                                                        avatarState.editorMode,
                                                    avatarBytes: avatarState
                                                        .previewBytes,
                                                    showRotationTimer:
                                                        avatarState
                                                            .carouselRunning,
                                                    rotationStartedAt:
                                                        avatarState
                                                            .carouselStartedAt,
                                                    rotationDuration:
                                                        SignupAvatarCubit
                                                            .avatarCarouselInterval,
                                                    cropBytes: avatarState
                                                        .avatar
                                                        ?.sourceBytes,
                                                    cropRect: avatarState
                                                        .avatar
                                                        ?.cropRect,
                                                    imageWidth: avatarState
                                                        .avatar
                                                        ?.sourceWidth
                                                        ?.toDouble(),
                                                    imageHeight: avatarState
                                                        .avatar
                                                        ?.sourceHeight
                                                        ?.toDouble(),
                                                    onCropChanged: (rect) =>
                                                        context
                                                            .read<
                                                              SignupAvatarCubit
                                                            >()
                                                            .updateCropRect(
                                                              rect,
                                                            ),
                                                    onCropReset: context
                                                        .read<
                                                          SignupAvatarCubit
                                                        >()
                                                        .resetCrop,
                                                    onCropCommitted: (rect) =>
                                                        context
                                                            .read<
                                                              SignupAvatarCubit
                                                            >()
                                                            .commitCrop(rect),
                                                    onShuffle: () => context
                                                        .read<
                                                          SignupAvatarCubit
                                                        >()
                                                        .pauseOnPreviewAvatar(
                                                          context.colorScheme,
                                                        ),
                                                    onUpload: context
                                                        .read<
                                                          SignupAvatarCubit
                                                        >()
                                                        .pickAvatarFromFiles,
                                                    onUseCurrent: () => context
                                                        .read<
                                                          SignupAvatarCubit
                                                        >()
                                                        .selectCarouselAvatar(),
                                                    useActionEnabled: avatarState
                                                        .canUseCarouselAvatar,
                                                    canShuffleBackground:
                                                        avatarState
                                                            .canShuffleBackground,
                                                    onShuffleBackground:
                                                        avatarState
                                                            .canShuffleBackground
                                                        ? () => context
                                                              .read<
                                                                SignupAvatarCubit
                                                              >()
                                                              .shuffleBackground(
                                                                context
                                                                    .colorScheme,
                                                              )
                                                        : null,
                                                  ),
                                                  Positioned(
                                                    top: spacing.xs,
                                                    right: spacing.xs,
                                                    child: AxiIconButton(
                                                      iconData: LucideIcons.x,
                                                      semanticLabel: context
                                                          .l10n
                                                          .commonClose,
                                                      tooltip: context
                                                          .l10n
                                                          .commonClose,
                                                      onPressed: () {
                                                        setState(() {
                                                          _showAvatarEditor =
                                                              false;
                                                        });
                                                      },
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              Form(
                                key: _formKeys[1],
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Padding(
                                      padding: fieldSpacing,
                                      child: PasswordInput(
                                        enabled: widget.enabled,
                                        readOnly:
                                            isBusy || _pwnedCheckInProgress,
                                        controller: _passwordTextController,
                                        focusNode: _passwordFocusNode,
                                        autofillHints: const [
                                          AutofillHints.newPassword,
                                        ],
                                        textInputAction: TextInputAction.next,
                                        onEditingComplete: () =>
                                            _password2FocusNode.requestFocus(),
                                      ),
                                    ),
                                    Padding(
                                      padding: fieldSpacing,
                                      child: PasswordInput(
                                        enabled: widget.enabled,
                                        readOnly:
                                            isBusy || _pwnedCheckInProgress,
                                        controller: _password2TextController,
                                        focusNode: _password2FocusNode,
                                        autofillHints: const [
                                          AutofillHints.newPassword,
                                        ],
                                        textInputAction: TextInputAction.next,
                                        onEditingComplete: () => unawaited(
                                          _handleContinuePressed(context),
                                        ),
                                        confirmValidator: (text) =>
                                            text != _passwordTextController.text
                                            ? context.l10n.authPasswordsMismatch
                                            : null,
                                      ),
                                    ),
                                    Padding(
                                      padding: fieldSpacing,
                                      child: AuthPasswordStrengthMeter(
                                        assessment: _passwordAssessment,
                                        showBreachWarning:
                                            _visibleSignupPasswordRisk ==
                                            AuthPasswordRisk.breached,
                                        showSafetyUnavailableWarning:
                                            _visibleSignupPasswordRisk ==
                                            AuthPasswordRisk.unavailable,
                                        animationDuration:
                                            baseAnimationDuration,
                                      ),
                                    ),
                                    Padding(
                                      padding:
                                          context.designMode.isRefined &&
                                              _visibleSignupPasswordRisk == null
                                          ? EdgeInsets.zero
                                          : fieldSpacing,
                                      child: AuthPasswordRiskNotice(
                                        focusNode: _passwordRiskFocusNode,
                                        risk: _visibleSignupPasswordRisk,
                                        allowed: _passwordRiskAcknowledged,
                                        enabled: widget.enabled,
                                        busy: isBusy || _pwnedCheckInProgress,
                                        showError: _showPasswordRiskError,
                                        animationDuration:
                                            baseAnimationDuration,
                                        resetTick: _passwordRiskResetTick,
                                        onChanged: (value) {
                                          setState(() {
                                            _acknowledgedPasswordRisk = value
                                                ? _visibleSignupPasswordRisk
                                                : null;
                                            if (value) {
                                              _showPasswordRiskError = false;
                                            }
                                          });
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Form(
                                key: _formKeys[2],
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Padding(
                                      padding:
                                          fieldSpacing +
                                          EdgeInsets.only(top: spacing.m),
                                      child: Builder(
                                        builder: (context) {
                                          final captchaLoading =
                                              _captchaLoadState ==
                                              _CaptchaLoadState.loading;
                                          final captchaUrl = _captchaSrcUrl;
                                          final captchaSurface =
                                              switch (_captchaLoadState) {
                                                _CaptchaLoadState.failed =>
                                                  const _CaptchaErrorSurface(),
                                                _CaptchaLoadState.ready ||
                                                _CaptchaLoadState.loading ||
                                                _CaptchaLoadState.idle =>
                                                  captchaUrl == null
                                                      ? const _CaptchaSkeleton()
                                                      : _CaptchaImage(
                                                          url: captchaUrl,
                                                          onLoaded: () =>
                                                              _markCaptchaImageLoaded(
                                                                captchaUrl,
                                                              ),
                                                          onError: () =>
                                                              _handleCaptchaImageError(
                                                                captchaUrl,
                                                              ),
                                                        ),
                                              };
                                          return Align(
                                            alignment: Alignment.centerLeft,
                                            child: Wrap(
                                              spacing: spacing.s,
                                              runSpacing: spacing.s,
                                              children: [
                                                Semantics(
                                                  label: context
                                                      .l10n
                                                      .signupCaptchaChallenge,
                                                  hint: context
                                                      .l10n
                                                      .signupCaptchaInstructions,
                                                  image: true,
                                                  child: _CaptchaFrame(
                                                    constraints: BoxConstraints(
                                                      minHeight: captchaHeight,
                                                      maxHeight: captchaHeight,
                                                      minWidth: captchaWidth,
                                                      maxWidth: captchaWidth,
                                                    ),
                                                    child: captchaSurface,
                                                  ),
                                                ),
                                                Semantics(
                                                  button: true,
                                                  enabled:
                                                      formEnabled &&
                                                      !captchaLoading,
                                                  label: context
                                                      .l10n
                                                      .signupCaptchaReload,
                                                  hint: context
                                                      .l10n
                                                      .signupCaptchaReloadHint,
                                                  child: AxiIconButton(
                                                    iconData:
                                                        LucideIcons.refreshCw,
                                                    semanticLabel: context
                                                        .l10n
                                                        .signupCaptchaReload,
                                                    tooltip: context
                                                        .l10n
                                                        .signupCaptchaReload,
                                                    tapTargetSize:
                                                        sizing.appBarHeight,
                                                    onPressed:
                                                        !formEnabled ||
                                                            captchaLoading
                                                        ? null
                                                        : () =>
                                                              _reloadCaptcha(),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                    Padding(
                                      padding: fieldSpacing,
                                      child: SizedBox(
                                        width: captchaWidth,
                                        child: AxiTextFormField(
                                          variant: context.designMode.isRefined
                                              ? AxiInputVariant.outlined
                                              : AxiInputVariant.ghost,
                                          autocorrect: false,
                                          keyboardType: TextInputType.number,
                                          placeholder: Text(
                                            context
                                                .l10n
                                                .signupCaptchaPlaceholder,
                                          ),
                                          enabled: widget.enabled,
                                          readOnly: isBusy,
                                          onEditingComplete: isBusy
                                              ? () {}
                                              : null,
                                          controller: _captchaTextController,
                                          focusNode: _captchaFocusNode,
                                          textInputAction: TextInputAction.done,
                                          validator: (text) {
                                            final value = text;
                                            if (value.isEmpty) {
                                              return context
                                                  .l10n
                                                  .signupCaptchaValidation;
                                            }
                                            return null;
                                          },
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: fieldSpacing,
                                      child: TermsCheckbox(
                                        enabled: widget.enabled,
                                        busy: isBusy,
                                      ),
                                    ),
                                    if (!_passwordWasSkipped)
                                      Padding(
                                        padding: fieldSpacing,
                                        child: AxiCheckboxFormField(
                                          key: _rememberMeFieldKey,
                                          enabled: widget.enabled,
                                          busy: isBusy,
                                          initialValue: rememberMe,
                                          inputLabel: Text(
                                            context.l10n.authRememberMeLabel,
                                            style: context.designMode.isRefined
                                                ? context.textTheme.supporting
                                                : null,
                                          ),
                                          onChanged: (value) async {
                                            setState(() {
                                              rememberMe = value;
                                            });
                                            await context
                                                .read<AuthenticationCubit>()
                                                .persistRememberMeChoice(
                                                  rememberMe,
                                                );
                                          },
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ][_currentIndex],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: spacing.s),
                    Padding(
                      padding: horizontalPadding,
                      child: Builder(
                        builder: (context) {
                          final isPasswordStep = _currentIndex == 1;
                          final isCheckingPwned =
                              isPasswordStep && _pwnedCheckInProgress;
                          final showBackButton = _currentIndex >= 1;
                          final showNextButton =
                              _currentIndex < _formKeys.length - 1;
                          final showSubmitButton = !showNextButton;
                          final showSkipPasswordButton =
                              showNextButton && isPasswordStep;

                          final backButton = AxiAnimatedSize(
                            duration: baseAnimationDuration,
                            curve: Curves.easeInOut,
                            alignment: Alignment.centerLeft,
                            child: showBackButton
                                ? Padding(
                                    padding: EdgeInsets.only(right: spacing.s),
                                    child: AxiButton.secondary(
                                      onPressed: !formEnabled || isCheckingPwned
                                          ? null
                                          : _goToPreviousSignupStep,
                                      child: Text(context.l10n.commonBack),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          );

                          final continueButton = showNextButton
                              ? AxiButton.primary(
                                  widthBehavior: context.designMode.isRefined
                                      ? AxiButtonWidth.expand
                                      : AxiButtonWidth.fit,
                                  loading: isCheckingPwned,
                                  onPressed:
                                      !formEnabled ||
                                          isCheckingPwned ||
                                          avatarState.processing
                                      ? null
                                      : () async {
                                          await _handleContinuePressed(context);
                                        },
                                  child: Text(context.l10n.signupContinue),
                                )
                              : const SizedBox.shrink();

                          final skipPasswordButton = showSkipPasswordButton
                              ? AxiButton.secondary(
                                  onPressed:
                                      !formEnabled ||
                                          isCheckingPwned ||
                                          avatarState.processing
                                      ? null
                                      : () =>
                                            _handleSkipPasswordPressed(context),
                                  child: Text(context.l10n.signupSkipPassword),
                                )
                              : const SizedBox.shrink();

                          final submitButton = showSubmitButton
                              ? AxiButton.primary(
                                  widthBehavior: context.designMode.isRefined
                                      ? AxiButtonWidth.expand
                                      : AxiButtonWidth.fit,
                                  loading: isBusy,
                                  onPressed:
                                      !formEnabled ||
                                          cleanupBlocked ||
                                          avatarState.processing
                                      ? null
                                      : () => _onPressed(context),
                                  child: Text(context.l10n.authSignUp),
                                )
                              : const SizedBox.shrink();

                          if (context.designMode.isRefined) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (showNextButton) continueButton,
                                if (showSubmitButton) submitButton,
                                if (showBackButton ||
                                    showSkipPasswordButton) ...[
                                  SizedBox(height: spacing.fieldGap),
                                  AxiSeparatedActions(
                                    leading: [if (showBackButton) backButton],
                                    trailing: [
                                      if (showSkipPasswordButton)
                                        skipPasswordButton,
                                    ],
                                  ),
                                ],
                              ],
                            );
                          }
                          if (showSkipPasswordButton) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Wrap(
                                    spacing: spacing.s,
                                    runSpacing: spacing.s,
                                    children: [backButton, continueButton],
                                  ),
                                ),
                                SizedBox(width: spacing.xl),
                                skipPasswordButton,
                              ],
                            );
                          }

                          return Wrap(
                            spacing: spacing.s,
                            runSpacing: spacing.s,
                            children: [
                              backButton,
                              if (showNextButton) continueButton,
                              if (showSubmitButton) submitButton,
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  bool _isLoadingForState(AuthenticationState state) {
    final isSubmittingLastStep =
        state is AuthenticationSignUpInProgress &&
        state.fromSubmission &&
        _currentIndex == _formKeys.length - 1;
    final isPostSubmitState =
        state is AuthenticationLogInInProgress ||
        state is AuthenticationComplete;
    return isSubmittingLastStep || isPostSubmitState;
  }

  @override
  bool get wantKeepAlive => true;
}

class _SignupServerSelection extends StatelessWidget {
  const _SignupServerSelection({required this.config, required this.onChanged});

  final EndpointConfig? config;
  final ValueChanged<EndpointConfig> onChanged;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: context.sizing.authFormMaxWidth),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AxiSelectionArea(
            child: Text(
              context.l10n.signupTitle,
              style: context.textTheme.authTitle,
            ),
          ),
          SizedBox(height: context.spacing.m),
          SignupRegisterLink(suffix: context.l10n.signupRegisterSheetSuffix),
          SizedBox(height: context.spacing.l),
          AxiAdaptiveRow(
            wrapWhenNeeded: false,
            leading: AxiSelectionArea(
              child: Text(
                context.l10n.authCustomServerTitle,
                style: context.textTheme.fieldLabel,
              ),
            ),
            trailing: SignupEndpointSuffix(
              config: config,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    ),
  );
}

class _SignupProgressMeter extends StatelessWidget {
  const _SignupProgressMeter({
    required this.progressValue,
    required this.currentStepIndex,
    required this.totalSteps,
    required this.currentStepLabel,
  });

  final double progressValue;
  final int currentStepIndex;
  final int totalSteps;
  final String currentStepLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final motion = context.motion;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final targetPercent = (progressValue * 100).clamp(0.0, 100.0);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: targetPercent),
      duration: baseAnimationDuration,
      curve: Curves.easeInOut,
      builder: (context, animatedPercent, child) {
        final clampedPercent = animatedPercent.clamp(0.0, 100.0);
        final fillFraction = (clampedPercent / 100).clamp(0.0, 1.0);
        final currentStepNumber = (currentStepIndex + 1)
            .clamp(1, totalSteps)
            .toInt();
        final percentLabel = context.l10n.commonPercentLabel(
          clampedPercent.round(),
        );
        final barHeight = sizing.progressIndicatorBarHeight;
        final barRadius = context.radius;
        return Semantics(
          label: context.l10n.signupProgressLabel,
          value: context.l10n.signupProgressValue(
            currentStepNumber,
            currentStepLabel,
            clampedPercent.round(),
            totalSteps,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: spacing.m,
                runSpacing: spacing.xs,
                children: [
                  Text(
                    context.l10n.signupProgressSection,
                    style: context.textTheme.muted,
                  ),
                  Text(percentLabel, style: context.textTheme.muted),
                ],
              ),
              SizedBox(height: spacing.s),
              Stack(
                children: [
                  Container(
                    height: barHeight,
                    decoration: BoxDecoration(
                      color: context.designMode.isRefined
                          ? colors.border
                          : colors.muted.withValues(
                              alpha: motion.tapHoverAlpha,
                            ),
                      borderRadius: barRadius,
                    ),
                  ),
                  FractionallySizedBox(
                    widthFactor: fillFraction,
                    child: Container(
                      height: barHeight,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: barRadius,
                      ),
                    ),
                  ),
                ],
              ),
              if (!context.designMode.isRefined) SizedBox(height: spacing.m),
            ],
          ),
        );
      },
    );
  }
}

class _CaptchaFrame extends StatelessWidget {
  const _CaptchaFrame({required this.child, required this.constraints});

  final Widget child;
  final BoxConstraints constraints;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final borderSide = context.borderSide;
    final radius = context.radius;
    return ConstrainedBox(
      constraints: constraints,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.fromBorderSide(borderSide),
          color: colors.card,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: SizedBox.expand(child: child),
        ),
      ),
    );
  }
}

class _CaptchaImage extends StatefulWidget {
  const _CaptchaImage({
    required this.url,
    required this.onLoaded,
    required this.onError,
  });

  final String url;
  final VoidCallback onLoaded;
  final VoidCallback onError;

  @override
  State<_CaptchaImage> createState() => _CaptchaImageState();
}

class _CaptchaImageState extends State<_CaptchaImage> {
  bool _isReady = false;
  bool _readyNotified = false;

  @override
  void didUpdateWidget(covariant _CaptchaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _isReady = false;
      _readyNotified = false;
    }
  }

  void _handleImageReady() {
    if (_readyNotified) return;
    _readyNotified = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _isReady = true;
      });
      widget.onLoaded();
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
        final image = Image(
          image: resizeImageProviderToFit(
            provider: NetworkImage(widget.url),
            width: resolveImageCacheDimension(
              logicalExtent: constraints.maxWidth,
              devicePixelRatio: devicePixelRatio,
            ),
            height: resolveImageCacheDimension(
              logicalExtent: constraints.maxHeight,
              devicePixelRatio: devicePixelRatio,
            ),
          ),
          fit: BoxFit.contain,
          excludeFromSemantics: true,
          frameBuilder: (context, child, frame, _) {
            if (frame != null) {
              _handleImageReady();
            }
            return child;
          },
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) {
              return child;
            }
            return child;
          },
          errorBuilder: (context, error, stackTrace) {
            widget.onError();
            return const _CaptchaSkeleton();
          },
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            AnimatedOpacity(
              opacity: _isReady ? 0 : 1,
              duration: baseAnimationDuration,
              child: const _CaptchaSkeleton(),
            ),
            AnimatedOpacity(
              opacity: _isReady ? 1 : 0,
              duration: baseAnimationDuration,
              child: image,
            ),
          ],
        );
      },
    );
  }
}

class _CaptchaSkeleton extends StatefulWidget {
  const _CaptchaSkeleton();

  @override
  State<_CaptchaSkeleton> createState() => _CaptchaSkeletonState();
}

class _CaptchaErrorSurface extends StatelessWidget {
  const _CaptchaErrorSurface();

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final spacing = context.spacing;
    final textTheme = context.textTheme;
    return ColoredBox(
      color: colors.card,
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(spacing.s),
          child: Text(
            context.l10n.signupCaptchaFailed,
            textAlign: TextAlign.center,
            style: textTheme.small.copyWith(color: colors.destructive),
          ),
        ),
      ),
    );
  }
}

class _CaptchaSkeletonState extends State<_CaptchaSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration = context.motion.shimmerDuration;
    if (context.reduceOrnamentalMotion) {
      _controller
        ..stop()
        ..value = 0.5;
      return;
    }
    if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = context.motion;
    final baseAlpha = (motion.tapHoverAlpha + motion.tapSplashAlpha).clamp(
      0.0,
      1.0,
    );
    final highlightAlpha = (motion.tapFocusAlpha + motion.tapSplashAlpha).clamp(
      0.0,
      1.0,
    );
    final base = context.colorScheme.border.withValues(alpha: baseAlpha);
    final highlight = context.colorScheme.card.withValues(
      alpha: highlightAlpha,
    );
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final shimmer = _controller.value;
          final start = (shimmer - 0.25).clamp(0.0, 1.0);
          final mid = shimmer.clamp(0.0, 1.0);
          final end = (shimmer + 0.25).clamp(0.0, 1.0);
          return SizedBox.expand(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [base, highlight, base],
                  stops: [start, mid, end],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
