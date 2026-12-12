// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/authentication/view/debug_delete_credentials.dart';
import 'package:axichat/src/authentication/view/endpoint_config_sheet.dart';
import 'package:axichat/src/authentication/view/login_form.dart';
import 'package:axichat/src/authentication/view/operation_progress_bar.dart';
import 'package:axichat/src/authentication/view/recovery_dialog.dart';
import 'package:axichat/src/authentication/view/signup_form.dart';
import 'package:axichat/src/avatar/bloc/signup_avatar_cubit.dart';
import 'package:axichat/src/calendar/view/shell/guest_calendar_widget.dart';
import 'package:axichat/src/avatar/app_icon_provider.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/capability.dart';
import 'package:axichat/src/common/legal_urls.dart';
import 'package:axichat/src/common/startup/auth_bootstrap.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/localization/view/language_selector.dart';
import 'package:axichat/src/service_advisory/bloc/service_advisory_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => LoginScreenState();
}

enum _AuthFlow { login, signup }

enum _SignupChoice { website, customServer }

class LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  _AuthFlow _selectedFlow = _AuthFlow.login;
  final _loginFormKey = GlobalKey();
  final _signupFormKey = GlobalKey();
  late AuthProgressController _authProgressController;
  bool _didSeedAuthState = false;
  bool _didPrecacheAxichatAppIcon = false;
  Future<bool>? _completion;
  bool _manualLoginStarted = false;
  late EndpointConfig? _loginTargetConfig;
  EndpointConfig? _signupEndpointConfig;
  Future<void>? _signupChoiceOperation;

  @override
  void initState() {
    super.initState();
    _authProgressController = AuthProgressController(vsync: this);
    _loginTargetConfig = null;
    _syncServiceAdvisoryPlacement();
    Future<void> restore() =>
        context.read<AuthenticationCubit>().restoreSavedLoginOnStartup(
          mayRestore: () =>
              mounted &&
              !_manualLoginStarted &&
              _selectedFlow == _AuthFlow.login,
        );
    unawaited(context.read<AuthBootstrap>().restoreOnStartup(restore));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didPrecacheAxichatAppIcon) {
      _didPrecacheAxichatAppIcon = true;
      unawaited(precacheAxichatAppIcon(context));
    }
    if (_didSeedAuthState) {
      return;
    }
    _didSeedAuthState = true;
    _handleAuthState(context.read<AuthenticationCubit>().state);
  }

  Duration _progressRampDuration(AuthenticationState state) {
    if (state is AuthenticationLogInInProgress &&
        state.usingStoredCredentials) {
      return authCompletionAnimationDuration;
    }
    return authProgressRampDuration;
  }

  void _startAuthProgress({
    required String label,
    required Duration rampDuration,
    bool offerCancel = false,
  }) {
    if (_authProgressController.snapshot.isVisible) {
      _authProgressController.continueWithLabel(
        label: label,
        rampDuration: rampDuration,
        offerCancel: offerCancel,
      );
      return;
    }
    _authProgressController.start(
      label: label,
      rampDuration: rampDuration,
      offerCancel: offerCancel,
    );
  }

  void _handleSubmissionRequested(_AuthFlow flow) {
    _selectFlow(flow);
    _completion = null;
  }

  void _selectFlow(_AuthFlow flow) {
    if (_selectedFlow == flow) return;
    setState(() {
      _selectedFlow = flow;
    });
    _syncServiceAdvisoryPlacement();
  }

  void _handleLoginTargetChanged(EndpointConfig? config) {
    if (_loginTargetConfig == config) return;
    _loginTargetConfig = config;
    _syncServiceAdvisoryPlacement();
  }

  void _syncServiceAdvisoryPlacement() {
    context.read<ServiceAdvisoryCubit>().setPlacement(
      _selectedFlow == _AuthFlow.login &&
              (_loginTargetConfig?.isAxiImDomain ?? false)
          ? ServiceAdvisoryPlacement.login
          : ServiceAdvisoryPlacement.hidden,
    );
  }

  Future<void> _showRecoveryDialog() async {
    await showAccountRecoveryDialog(context);
  }

  Future<void> _showSignupChoices() {
    final pending = _signupChoiceOperation;
    if (pending != null) return pending;
    final operation = _chooseSignup();
    setState(() {
      _signupChoiceOperation = operation;
    });
    return operation.whenComplete(() {
      if (mounted) {
        setState(() => _signupChoiceOperation = null);
      }
    });
  }

  Future<void> _chooseSignup() async {
    _manualLoginStarted = true;
    final choice = await showFadeScaleDialog<_SignupChoice>(
      context: context,
      builder: (_) => const _SignupChoiceDialog(),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case _SignupChoice.website:
        if (!Capability.canOpenExternalAccountPages) return;
        await openAxiLink(context, link: registerUrl, confirmBeforeOpen: false);
      case _SignupChoice.customServer:
        final config = await EndpointConfigSheet.show(
          context,
          mode: EndpointConfigSheetMode.signup,
          initialConfig:
              _signupEndpointConfig ?? const EndpointConfig(domain: ''),
        );
        if (!mounted || config == null) return;
        _handleSignupEndpointChanged(config);
        _selectFlow(_AuthFlow.signup);
    }
  }

  void _handleSignupEndpointChanged(EndpointConfig config) {
    setState(() => _signupEndpointConfig = config);
  }

  Future<void> _handleAuthState(AuthenticationState state) async {
    if (state is AuthenticationSignUpInProgress && !state.fromSubmission) {
      _completion = null;
      return;
    }
    if (state is AuthenticationSignUpInProgress) {
      _completion = null;
      _selectFlow(_AuthFlow.signup);
      _startAuthProgress(
        label: context.l10n.authCreatingAccount,
        rampDuration: _progressRampDuration(state),
      );
      return;
    }
    if (state is AuthenticationLogInInProgress) {
      _completion = null;
      if (state.fromSignup) {
        _selectFlow(_AuthFlow.signup);
        _startAuthProgress(
          label: context.l10n.authSecuringLogin,
          rampDuration: _progressRampDuration(state),
        );
      } else {
        _selectFlow(_AuthFlow.login);
        _startAuthProgress(
          label: context.l10n.authLoggingIn,
          rampDuration: _progressRampDuration(state),
          offerCancel: state.canCancel,
        );
      }
      return;
    }
    if (state is AuthenticationFailure ||
        state is AuthenticationSignupFailure) {
      _completion = null;
      await _authProgressController.fail(duration: baseAnimationDuration);
      return;
    }
    if (state is AuthenticationComplete && !state.foregroundAccess) {
      _completion = null;
      if (state.foregroundRestoring) {
        _startAuthProgress(
          label: context.l10n.authLoggingIn,
          rampDuration: authProgressRampDuration,
        );
      } else if (state.foregroundFailure != null) {
        await _authProgressController.fail(duration: baseAnimationDuration);
      } else {
        _authProgressController.reset();
      }
      return;
    }
    if (state is AuthenticationComplete) {
      await finishLoginProgress();
      return;
    }
    if (state is AuthenticationNone) {
      _completion = null;
      _authProgressController.reset();
      return;
    }
    if (state is AuthenticationCredentialStorageUnavailable) {
      _completion = null;
      _authProgressController.reset();
    }
  }

  Future<bool> finishLoginProgress() => _completion ??= _finishLoginProgress();

  Future<bool> _finishLoginProgress() async {
    if (!_authProgressController.snapshot.isVisible) return true;
    TextInput.finishAutofillContext();
    try {
      await _authProgressController.complete(
        duration:
            context.reduceOrnamentalMotion ||
                !TickerMode.valuesOf(context).enabled
            ? Duration.zero
            : authCompletionAnimationDuration,
      );
      await WidgetsBinding.instance.endOfFrame;
      return mounted;
    } on TickerCanceled {
      return false;
    }
  }

  @override
  void dispose() {
    _authProgressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final l10n = context.l10n;
    final spacing = context.spacing;
    final sizing = context.sizing;
    final borderSide = context.borderSide;
    final size = MediaQuery.sizeOf(context);
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    final allowSplitView =
        size.shortestSide >= compactDeviceBreakpoint &&
        size.width >= smallScreen &&
        size.width > size.height;
    return BlocConsumer<AuthenticationCubit, AuthenticationState>(
      listener: (context, state) => _handleAuthState(state),
      builder: (context, authenticationState) =>
          ValueListenableBuilder<AuthProgressSnapshot>(
            valueListenable: _authProgressController.listenable,
            builder: (context, progress, _) {
              final showProgressBar = progress.isVisible;
              final formsDisabled =
                  showProgressBar ||
                  authenticationState is AuthenticationSessionEnding ||
                  authenticationState
                      is AuthenticationCredentialStorageUnavailable;
              final showGuestCalendarShortcut =
                  !allowSplitView && !keyboardVisible && !showProgressBar;
              final header = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final formPaneWidth = allowSplitView
                          ? constraints.maxWidth * 3 / 10
                          : constraints.maxWidth;
                      final formMaxWidth = math.min(
                        sizing.authFormMaxWidth,
                        sizing.composeWindowWidth - spacing.m * 2,
                      );
                      return AxiAppBar(
                        startInset: context.designMode.isRefined
                            ? math.max(
                                spacing.m,
                                (formPaneWidth - formMaxWidth) / 2,
                              )
                            : null,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Flexible(
                              child: LanguageSelector(
                                compact: true,
                                labelStyle: LanguageLabelStyle.compact,
                              ),
                            ),
                            if (kDebugMode &&
                                authenticationState
                                    is! AuthenticationCredentialStorageUnavailable) ...[
                              SizedBox(width: spacing.s),
                              DeleteCredentialsButton(),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                  AxiAnimatedSize(
                    duration: baseAnimationDuration,
                    curve: Curves.easeInOut,
                    child:
                        showGuestCalendarShortcut &&
                            !context.designMode.isRefined
                        ? Column(
                            key: const ValueKey('auth-guest-calendar-shortcut'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(height: spacing.s),
                              AxiButton.outline(
                                key: const ValueKey(
                                  'auth-guest-calendar-button',
                                ),
                                size: AxiButtonSize.sm,
                                onPressed: () => context.go('/guest-calendar'),
                                child: Text(l10n.authGuestCalendarCta),
                              ),
                            ],
                          )
                        : const SizedBox.shrink(
                            key: ValueKey(
                              'auth-guest-calendar-shortcut-hidden',
                            ),
                          ),
                  ),
                ],
              );
              final formContent = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: sizing.composeWindowWidth,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AxiAnimatedSize(
                            alignment: context.designMode.isRefined
                                ? Alignment.topCenter
                                : Alignment.center,
                            duration: baseAnimationDuration,
                            curve: Curves.easeInOut,
                            child: AnimatedCrossFade(
                              firstCurve: Curves.easeInOut,
                              secondCurve: Curves.easeInOut,
                              sizeCurve: Curves.easeInOut,
                              duration: baseAnimationDuration,
                              crossFadeState: _selectedFlow == _AuthFlow.login
                                  ? CrossFadeState.showFirst
                                  : CrossFadeState.showSecond,
                              firstChild: IgnorePointer(
                                ignoring:
                                    formsDisabled ||
                                    _selectedFlow != _AuthFlow.login,
                                child: Padding(
                                  padding: context.designMode.isRefined
                                      ? EdgeInsets.symmetric(
                                          horizontal: spacing.m,
                                        )
                                      : EdgeInsets.all(spacing.m),
                                  child: LoginForm(
                                    onEdited: () {
                                      _manualLoginStarted = true;
                                    },
                                    key: _loginFormKey,
                                    busy: showProgressBar,
                                    enabled: !formsDisabled,
                                    onRecovery: _showRecoveryDialog,
                                    onTargetChanged: _handleLoginTargetChanged,
                                    onSubmitStart: () =>
                                        _handleSubmissionRequested(
                                          _AuthFlow.login,
                                        ),
                                  ),
                                ),
                              ),
                              secondChild: IgnorePointer(
                                ignoring:
                                    formsDisabled ||
                                    _selectedFlow != _AuthFlow.signup,
                                child: Padding(
                                  padding: context.designMode.isRefined
                                      ? EdgeInsets.symmetric(
                                          horizontal: spacing.m,
                                        )
                                      : EdgeInsets.all(spacing.m),
                                  child: SignupForm(
                                    key: _signupFormKey,
                                    endpointConfig: _signupEndpointConfig,
                                    onEndpointChanged:
                                        _handleSignupEndpointChanged,
                                    visible: _selectedFlow == _AuthFlow.signup,
                                    busy: showProgressBar,
                                    enabled: !formsDisabled,
                                    onSubmitStart: () =>
                                        _handleSubmissionRequested(
                                          _AuthFlow.signup,
                                        ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (!context.designMode.isRefined) ...[
                            SizedBox(height: spacing.m),
                            BlocSelector<
                              AuthenticationCubit,
                              AuthenticationState,
                              bool
                            >(
                              selector: (state) => state.config.isAxiImDomain,
                              builder: (context, isAxiImDomain) {
                                if (showProgressBar ||
                                    _selectedFlow != _AuthFlow.login ||
                                    !isAxiImDomain) {
                                  return const SizedBox.shrink();
                                }
                                return Center(
                                  child: AxiButton(
                                    size: AxiButtonSize.sm,
                                    variant: AxiButtonVariant.link,
                                    onPressed: formsDisabled
                                        ? null
                                        : () async =>
                                              await _showRecoveryDialog(),
                                    child: Text(
                                      l10n.authForgotUsernameOrPassword,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (context.designMode.isRefined || !showProgressBar)
                    SizedBox(
                      height: context.designMode.isRefined
                          ? spacing.l
                          : spacing.m,
                    ),
                  AnimatedSwitcher(
                    duration: baseAnimationDuration,
                    layoutBuilder: (currentChild, previousChildren) =>
                        context.designMode.isRefined
                        ? currentChild ?? const SizedBox.shrink()
                        : AnimatedSwitcher.defaultLayoutBuilder(
                            currentChild,
                            previousChildren,
                          ),
                    child: showProgressBar
                        ? Padding(
                            key: const ValueKey('auth-progress-bar'),
                            padding: context.designMode.isRefined
                                ? EdgeInsets.symmetric(horizontal: spacing.m)
                                : EdgeInsets.zero,
                            child: Center(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: context.designMode.isRefined
                                      ? sizing.authFormMaxWidth
                                      : sizing.composeWindowWidth,
                                ),
                                child: Padding(
                                  padding: context.designMode.isRefined
                                      ? EdgeInsets.zero
                                      : EdgeInsets.symmetric(
                                          horizontal: spacing.m,
                                        ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      OperationProgressBar(
                                        animation:
                                            _authProgressController.animation,
                                        visible: showProgressBar,
                                        label: progress.label,
                                        animationDuration:
                                            baseAnimationDuration,
                                      ),
                                      if (authenticationState
                                          case final AuthenticationLogInInProgress
                                              login
                                          when progress.phase ==
                                                  AuthProgressPhase.stalled &&
                                              !login.fromSignup &&
                                              login.cancellation !=
                                                  LoginCancellation
                                                      .unavailable) ...[
                                        SizedBox(height: spacing.s),
                                        Align(
                                          alignment:
                                              AlignmentDirectional.centerStart,
                                          child: AxiButton.secondary(
                                            loading:
                                                login.cancellation ==
                                                LoginCancellation.requested,
                                            onPressed: login.canCancel
                                                ? () => context
                                                      .read<
                                                        AuthenticationCubit
                                                      >()
                                                      .cancelLogin(login)
                                                : null,
                                            child: Text(l10n.authCancelLogin),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          )
                        : KeyedSubtree(
                            key: const ValueKey('auth-toggle-button'),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Center(
                                  child: AxiButton(
                                    size: context.designMode.isRefined
                                        ? AxiButtonSize.regular
                                        : AxiButtonSize.sm,
                                    variant: context.designMode.isRefined
                                        ? AxiButtonVariant.ghost
                                        : AxiButtonVariant.link,
                                    leading: context.designMode.isRefined
                                        ? Icon(
                                            LucideIcons.arrowLeft,
                                            size: sizing.iconButtonIconSize,
                                          )
                                        : null,
                                    trailing: context.designMode.isRefined
                                        ? Icon(
                                            null,
                                            size: sizing.iconButtonIconSize,
                                          )
                                        : null,
                                    busy: _signupChoiceOperation != null,
                                    onPressed:
                                        formsDisabled ||
                                            _signupChoiceOperation != null
                                        ? null
                                        : _selectedFlow == _AuthFlow.login
                                        ? _showSignupChoices
                                        : () => _selectFlow(_AuthFlow.login),
                                    child: Text(
                                      _selectedFlow == _AuthFlow.login
                                          ? context.designMode.isRefined
                                                ? l10n.authSignUp
                                                : l10n.authToggleSignup
                                          : context.designMode.isRefined
                                          ? l10n.authLogin
                                          : l10n.authToggleLogin,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                ],
              );
              final desktopBody = AxiAdaptiveLayout(
                allowSplitView: allowSplitView,
                primaryFlex: 3,
                secondaryFlex: 7,
                secondaryPadding: EdgeInsets.zero,
                centerSecondary: false,
                secondaryAlignment: Alignment.topLeft,
                primaryPadding: EdgeInsets.zero,
                primaryChild: LayoutBuilder(
                  builder: (context, constraints) {
                    return Align(
                      alignment: context.designMode.isRefined
                          ? Alignment.topCenter
                          : Alignment.center,
                      child: SizedBox(
                        width: constraints.maxWidth,
                        child: SingleChildScrollView(
                          padding: context.designMode.isRefined
                              ? EdgeInsets.symmetric(vertical: spacing.l)
                              : EdgeInsets.zero,
                          child: formContent,
                        ),
                      ),
                    );
                  },
                ),
                secondaryChild: Stack(
                  fit: StackFit.expand,
                  children: [
                    GuestCalendarWidget(
                      showBackButton: false,
                      showPreviewOverlay: allowSplitView,
                    ),
                    IgnorePointer(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          width: borderSide.width,
                          color: borderSide.color,
                        ),
                      ),
                    ),
                  ],
                ),
              );
              return Scaffold(
                body: SafeArea(
                  child: BlocProvider(
                    create: (_) => SignupAvatarCubit(),
                    child: ColoredBox(
                      color: colors.background,
                      child: allowSplitView
                          ? CustomScrollView(
                              slivers: [
                                SliverToBoxAdapter(child: header),
                                SliverFillRemaining(
                                  hasScrollBody: true,
                                  child: desktopBody,
                                ),
                              ],
                            )
                          : AxiPinnedScrollView(
                              fillViewport: true,
                              header: header,
                              body: Padding(
                                padding: context.designMode.isRefined
                                    ? EdgeInsets.symmetric(vertical: spacing.l)
                                    : EdgeInsets.zero,
                                child: formContent,
                              ),
                              footer: context.designMode.isRefined
                                  ? _AuthGuestCalendarShortcut(
                                      visible: showGuestCalendarShortcut,
                                    )
                                  : null,
                            ),
                    ),
                  ),
                ),
              );
            },
          ),
    );
  }
}

class _SignupChoiceDialog extends StatelessWidget {
  const _SignupChoiceDialog();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AxiDialog(
      title: Text(l10n.signupAccountChoiceTitle),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AxiSelectionArea(
            child: Text(
              l10n.signupAccountChoiceDescription,
              style: context.textTheme.supporting,
            ),
          ),
          SizedBox(height: context.spacing.m),
          if (Capability.canOpenExternalAccountPages) ...[
            AxiButton.primary(
              semanticLink: Uri.parse(registerUrl),
              widthBehavior: AxiButtonWidth.expand,
              trailing: Icon(
                LucideIcons.externalLink,
                size: context.sizing.menuItemIconSize,
              ),
              onPressed: () => Navigator.of(context).pop(_SignupChoice.website),
              child: Text(l10n.signupCreateOnWebsite),
            ),
            SizedBox(height: context.spacing.l),
          ],
          AxiButton.secondary(
            widthBehavior: AxiButtonWidth.expand,
            onPressed: () =>
                Navigator.of(context).pop(_SignupChoice.customServer),
            child: Text(l10n.signupUseAnotherServer),
          ),
        ],
      ),
    );
  }
}

class _AuthGuestCalendarShortcut extends StatelessWidget {
  const _AuthGuestCalendarShortcut({required this.visible});

  final bool visible;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeFocus(
        excluding: !visible,
        child: ExcludeSemantics(
          excluding: !visible,
          child: ClipRect(
            child: AnimatedSwitcher(
              duration: context.reduceOrnamentalMotion
                  ? Duration.zero
                  : baseAnimationDuration,
              switchInCurve: Curves.easeInOut,
              switchOutCurve: Curves.easeInOut,
              transitionBuilder: (child, animation) => SizeTransition(
                sizeFactor: animation,
                alignment: Alignment.bottomCenter,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: context.motion.pageVerticalSlideOffset,
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: visible
                  ? Padding(
                      key: const ValueKey('auth-guest-calendar-shortcut'),
                      padding: EdgeInsets.all(context.spacing.m),
                      child: AxiButton.outline(
                        key: const ValueKey('auth-guest-calendar-button'),
                        size: AxiButtonSize.sm,
                        onPressed: () => context.go('/guest-calendar'),
                        child: Text(context.l10n.authGuestCalendarCta),
                      ),
                    )
                  : const SizedBox.shrink(
                      key: ValueKey('auth-guest-calendar-shortcut-hidden'),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
