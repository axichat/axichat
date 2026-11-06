// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:async';
import 'dart:math' as math;

import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/authentication/view/debug_delete_credentials.dart';
import 'package:axichat/src/authentication/view/login_form.dart';
import 'package:axichat/src/authentication/view/operation_progress_bar.dart';
import 'package:axichat/src/authentication/view/recovery_dialog.dart';
import 'package:axichat/src/authentication/view/signup_form.dart';
import 'package:axichat/src/avatar/bloc/signup_avatar_cubit.dart';
import 'package:axichat/src/calendar/view/shell/guest_calendar_widget.dart';
import 'package:axichat/src/avatar/app_icon_provider.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/startup/auth_bootstrap.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/localization/view/language_selector.dart';
import 'package:axichat/src/service_advisory/bloc/service_advisory_cubit.dart';
import 'package:axichat/src/settings/view/design_preview_controls.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

enum _AuthFlow { login, signup }

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  _AuthFlow _selectedFlow = _AuthFlow.login;
  final _loginFormKey = GlobalKey();
  final _signupFormKey = GlobalKey();
  late AuthProgressController _authProgressController;
  bool _didSeedAuthState = false;
  bool _didPrecacheAxichatAppIcon = false;
  bool _completionHandled = false;
  bool _manualLoginStarted = false;
  late EndpointConfig? _loginTargetConfig;

  @override
  void initState() {
    super.initState();
    _authProgressController = AuthProgressController(vsync: this);
    _loginTargetConfig = context.read<AuthenticationCubit>().state.config;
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
  }) {
    if (_authProgressController.snapshot.isVisible) {
      _authProgressController.continueWithLabel(
        label: label,
        rampDuration: rampDuration,
      );
      return;
    }
    _authProgressController.start(label: label, rampDuration: rampDuration);
  }

  void _handleSubmissionRequested(_AuthFlow flow) {
    _selectFlow(flow);
    _completionHandled = false;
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

  Future<void> _handleAuthState(AuthenticationState state) async {
    if (state is AuthenticationSignUpInProgress && !state.fromSubmission) {
      _completionHandled = false;
      return;
    }
    if (state is AuthenticationSignUpInProgress) {
      _completionHandled = false;
      _selectFlow(_AuthFlow.signup);
      _startAuthProgress(
        label: context.l10n.authCreatingAccount,
        rampDuration: _progressRampDuration(state),
      );
      return;
    }
    if (state is AuthenticationLogInInProgress) {
      _completionHandled = false;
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
        );
      }
      return;
    }
    if (state is AuthenticationFailure ||
        state is AuthenticationSignupFailure) {
      _completionHandled = false;
      await _authProgressController.fail(duration: baseAnimationDuration);
      return;
    }
    if (state is AuthenticationComplete && !state.foregroundAccess) {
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
      if (_completionHandled) {
        return;
      }
      if (_authProgressController.snapshot.phase == AuthProgressPhase.idle) {
        _completionHandled = true;
        return;
      }
      _completionHandled = true;
      TextInput.finishAutofillContext();
      await _authProgressController.complete(
        duration: authCompletionAnimationDuration,
      );
      return;
    }
    if (state is AuthenticationNone) {
      _completionHandled = false;
      _authProgressController.reset();
      return;
    }
    if (state is AuthenticationCredentialStorageUnavailable) {
      _completionHandled = false;
      _authProgressController.reset();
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
      builder: (context, authenticationState) => ValueListenableBuilder<AuthProgressSnapshot>(
        valueListenable: _authProgressController.listenable,
        builder: (context, progress, _) {
          final showProgressBar = progress.isVisible;
          final formsDisabled =
              showProgressBar ||
              authenticationState is AuthenticationSessionEnding ||
              authenticationState is AuthenticationCredentialStorageUnavailable;
          final showGuestCalendarShortcut =
              !allowSplitView && !keyboardVisible && !showProgressBar;
          return Scaffold(
            body: SafeArea(
              child: BlocProvider(
                create: (_) => SignupAvatarCubit(),
                child: ColoredBox(
                  color: colors.background,
                  child: CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: LayoutBuilder(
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
                                  SizedBox(width: spacing.s),
                                  Flexible(
                                    child: DesignPreviewButton(
                                      compact: context.designMode.isRefined,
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
                      ),
                      SliverToBoxAdapter(
                        child: AxiAnimatedSize(
                          duration: baseAnimationDuration,
                          curve: Curves.easeInOut,
                          child:
                              showGuestCalendarShortcut &&
                                  !context.designMode.isRefined
                              ? Column(
                                  key: const ValueKey(
                                    'auth-guest-calendar-shortcut',
                                  ),
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(height: spacing.s),
                                    AxiButton.outline(
                                      key: const ValueKey(
                                        'auth-guest-calendar-button',
                                      ),
                                      size: AxiButtonSize.sm,
                                      onPressed: () =>
                                          context.go('/guest-calendar'),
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
                      ),
                      SliverFillRemaining(
                        hasScrollBody: true,
                        child: Column(
                          children: [
                            Expanded(
                              child: AxiAdaptiveLayout(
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
                                              ? EdgeInsets.symmetric(
                                                  vertical: spacing.l,
                                                )
                                              : EdgeInsets.zero,
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Center(
                                                child: ConstrainedBox(
                                                  constraints: BoxConstraints(
                                                    maxWidth: sizing
                                                        .composeWindowWidth,
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .center,
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .center,
                                                    children: [
                                                      AxiAnimatedSize(
                                                        alignment:
                                                            context
                                                                .designMode
                                                                .isRefined
                                                            ? Alignment
                                                                  .topCenter
                                                            : Alignment.center,
                                                        duration:
                                                            baseAnimationDuration,
                                                        curve: Curves.easeInOut,
                                                        child: AnimatedCrossFade(
                                                          firstCurve:
                                                              Curves.easeInOut,
                                                          secondCurve:
                                                              Curves.easeInOut,
                                                          sizeCurve:
                                                              Curves.easeInOut,
                                                          duration:
                                                              baseAnimationDuration,
                                                          crossFadeState:
                                                              _selectedFlow ==
                                                                  _AuthFlow
                                                                      .login
                                                              ? CrossFadeState
                                                                    .showFirst
                                                              : CrossFadeState
                                                                    .showSecond,
                                                          firstChild: IgnorePointer(
                                                            ignoring:
                                                                formsDisabled ||
                                                                _selectedFlow !=
                                                                    _AuthFlow
                                                                        .login,
                                                            child: Padding(
                                                              padding:
                                                                  context
                                                                      .designMode
                                                                      .isRefined
                                                                  ? EdgeInsets.symmetric(
                                                                      horizontal:
                                                                          spacing
                                                                              .m,
                                                                    )
                                                                  : EdgeInsets.all(
                                                                      spacing.m,
                                                                    ),
                                                              child: LoginForm(
                                                                onEdited: () {
                                                                  _manualLoginStarted =
                                                                      true;
                                                                },
                                                                key:
                                                                    _loginFormKey,
                                                                busy:
                                                                    showProgressBar,
                                                                enabled:
                                                                    !formsDisabled,
                                                                onRecovery:
                                                                    _showRecoveryDialog,
                                                                onTargetChanged:
                                                                    _handleLoginTargetChanged,
                                                                onSubmitStart: () =>
                                                                    _handleSubmissionRequested(
                                                                      _AuthFlow
                                                                          .login,
                                                                    ),
                                                              ),
                                                            ),
                                                          ),
                                                          secondChild: IgnorePointer(
                                                            ignoring:
                                                                formsDisabled ||
                                                                _selectedFlow !=
                                                                    _AuthFlow
                                                                        .signup,
                                                            child: Padding(
                                                              padding:
                                                                  context
                                                                      .designMode
                                                                      .isRefined
                                                                  ? EdgeInsets.symmetric(
                                                                      horizontal:
                                                                          spacing
                                                                              .m,
                                                                    )
                                                                  : EdgeInsets.all(
                                                                      spacing.m,
                                                                    ),
                                                              child: SignupForm(
                                                                key:
                                                                    _signupFormKey,
                                                                visible:
                                                                    _selectedFlow ==
                                                                    _AuthFlow
                                                                        .signup,
                                                                busy:
                                                                    showProgressBar,
                                                                enabled:
                                                                    !formsDisabled,
                                                                onSubmitStart: () =>
                                                                    _handleSubmissionRequested(
                                                                      _AuthFlow
                                                                          .signup,
                                                                    ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      if (!context
                                                          .designMode
                                                          .isRefined) ...[
                                                        SizedBox(
                                                          height: spacing.m,
                                                        ),
                                                        BlocSelector<
                                                          AuthenticationCubit,
                                                          AuthenticationState,
                                                          bool
                                                        >(
                                                          selector: (state) =>
                                                              state
                                                                  .config
                                                                  .isAxiImDomain,
                                                          builder:
                                                              (
                                                                context,
                                                                isAxiImDomain,
                                                              ) {
                                                                if (showProgressBar ||
                                                                    _selectedFlow !=
                                                                        _AuthFlow
                                                                            .login ||
                                                                    !isAxiImDomain) {
                                                                  return const SizedBox.shrink();
                                                                }
                                                                return Center(
                                                                  child: AxiButton(
                                                                    size:
                                                                        AxiButtonSize
                                                                            .sm,
                                                                    variant:
                                                                        AxiButtonVariant
                                                                            .link,
                                                                    onPressed:
                                                                        formsDisabled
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
                                              if (context
                                                      .designMode
                                                      .isRefined ||
                                                  !showProgressBar)
                                                SizedBox(
                                                  height:
                                                      context
                                                          .designMode
                                                          .isRefined
                                                      ? spacing.l
                                                      : spacing.m,
                                                ),
                                              AnimatedSwitcher(
                                                duration: baseAnimationDuration,
                                                layoutBuilder:
                                                    (
                                                      currentChild,
                                                      previousChildren,
                                                    ) => context.designMode.isRefined
                                                    ? currentChild ??
                                                          const SizedBox.shrink()
                                                    : AnimatedSwitcher.defaultLayoutBuilder(
                                                        currentChild,
                                                        previousChildren,
                                                      ),
                                                child: showProgressBar
                                                    ? Padding(
                                                        key: const ValueKey(
                                                          'auth-progress-bar',
                                                        ),
                                                        padding:
                                                            context
                                                                .designMode
                                                                .isRefined
                                                            ? EdgeInsets.symmetric(
                                                                horizontal:
                                                                    spacing.m,
                                                              )
                                                            : EdgeInsets.zero,
                                                        child: Center(
                                                          child: ConstrainedBox(
                                                            constraints: BoxConstraints(
                                                              maxWidth:
                                                                  context
                                                                      .designMode
                                                                      .isRefined
                                                                  ? sizing
                                                                        .authFormMaxWidth
                                                                  : sizing
                                                                        .composeWindowWidth,
                                                            ),
                                                            child: Padding(
                                                              padding:
                                                                  context
                                                                      .designMode
                                                                      .isRefined
                                                                  ? EdgeInsets
                                                                        .zero
                                                                  : EdgeInsets.symmetric(
                                                                      horizontal:
                                                                          spacing
                                                                              .m,
                                                                    ),
                                                              child: OperationProgressBar(
                                                                animation:
                                                                    _authProgressController
                                                                        .animation,
                                                                visible:
                                                                    showProgressBar,
                                                                label: progress
                                                                    .label,
                                                                animationDuration:
                                                                    baseAnimationDuration,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      )
                                                    : KeyedSubtree(
                                                        key: const ValueKey(
                                                          'auth-toggle-button',
                                                        ),
                                                        child: Column(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .stretch,
                                                          children: [
                                                            Center(
                                                              child: AxiButton(
                                                                size:
                                                                    context
                                                                        .designMode
                                                                        .isRefined
                                                                    ? AxiButtonSize
                                                                          .regular
                                                                    : AxiButtonSize
                                                                          .sm,
                                                                variant:
                                                                    context
                                                                        .designMode
                                                                        .isRefined
                                                                    ? AxiButtonVariant
                                                                          .ghost
                                                                    : AxiButtonVariant
                                                                          .link,
                                                                leading:
                                                                    context
                                                                        .designMode
                                                                        .isRefined
                                                                    ? Icon(
                                                                        LucideIcons
                                                                            .arrowLeft,
                                                                        size: sizing
                                                                            .iconButtonIconSize,
                                                                      )
                                                                    : null,
                                                                trailing:
                                                                    context
                                                                        .designMode
                                                                        .isRefined
                                                                    ? Icon(
                                                                        null,
                                                                        size: sizing
                                                                            .iconButtonIconSize,
                                                                      )
                                                                    : null,
                                                                onPressed:
                                                                    formsDisabled
                                                                    ? null
                                                                    : () {
                                                                        final nextLogin =
                                                                            _selectedFlow ==
                                                                                _AuthFlow.login
                                                                            ? _AuthFlow.signup
                                                                            : _AuthFlow.login;
                                                                        _selectFlow(
                                                                          nextLogin,
                                                                        );
                                                                      },
                                                                child: Text(
                                                                  _selectedFlow ==
                                                                          _AuthFlow
                                                                              .login
                                                                      ? context.designMode.isRefined
                                                                            ? l10n.authSignUp
                                                                            : l10n.authToggleSignup
                                                                      : context
                                                                            .designMode
                                                                            .isRefined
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
                                          ),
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
                              ),
                            ),
                            if (context.designMode.isRefined)
                              _AuthGuestCalendarShortcut(
                                visible: showGuestCalendarShortcut,
                              ),
                          ],
                        ),
                      ),
                    ],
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
