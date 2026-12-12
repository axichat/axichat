// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/email_provisioning_client.dart'
    as provisioning;
import 'package:axichat/src/authentication/view/recovery_dialog.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AccountRecoverySettingsPage extends StatefulWidget {
  const AccountRecoverySettingsPage({super.key, this.active = true});

  final bool active;

  static String title(AppLocalizations l10n) => l10n.recoverySettingsTitle;

  @override
  State<AccountRecoverySettingsPage> createState() =>
      _AccountRecoverySettingsPageState();
}

Future<bool> showRecoveryEmailSetupDialog(
  BuildContext context, {
  required String accountJid,
  String? currentPassword,
  String? currentRecoveryEmail,
  bool recoveryEmailConfigured = false,
  bool allowPasswordPrompt = true,
}) async {
  final result = await _showRecoveryEmailSetupDialog(
    context,
    accountJid: accountJid,
    currentPassword: currentPassword,
    currentRecoveryEmail: currentRecoveryEmail,
    recoveryEmailConfigured: recoveryEmailConfigured,
    allowPasswordPrompt: allowPasswordPrompt,
  );
  return result != null;
}

Future<_RecoveryMutationResult?> _showRecoveryEmailSetupDialog(
  BuildContext context, {
  required String accountJid,
  String? currentPassword,
  String? currentRecoveryEmail,
  bool recoveryEmailConfigured = false,
  bool allowPasswordPrompt = true,
}) async {
  if (!context.read<SettingsCubit>().state.endpointConfig.isAxiImDomain ||
      !isAxiJid(accountJid)) {
    return null;
  }
  return showFadeScaleDialog<_RecoveryMutationResult>(
    context: context,
    builder: (_) => _RecoveryEmailSetupDialog(
      accountJid: accountJid,
      currentPassword: currentPassword,
      currentRecoveryEmail: currentRecoveryEmail,
      recoveryEmailConfigured: recoveryEmailConfigured,
      allowPasswordPrompt: allowPasswordPrompt,
    ),
  );
}

Future<bool> showRecoveryTotpSetupDialog(
  BuildContext context, {
  required String accountJid,
  String? currentPassword,
  bool totpConfigured = false,
  bool allowPasswordPrompt = true,
}) async {
  final result = await _showRecoveryTotpSetupDialog(
    context,
    accountJid: accountJid,
    currentPassword: currentPassword,
    totpConfigured: totpConfigured,
    allowPasswordPrompt: allowPasswordPrompt,
  );
  return result != null;
}

Future<_RecoveryMutationResult?> _showRecoveryTotpSetupDialog(
  BuildContext context, {
  required String accountJid,
  String? currentPassword,
  bool totpConfigured = false,
  bool allowPasswordPrompt = true,
}) async {
  if (!context.read<SettingsCubit>().state.endpointConfig.isAxiImDomain ||
      !isAxiJid(accountJid)) {
    return null;
  }
  return showFadeScaleDialog<_RecoveryMutationResult>(
    context: context,
    builder: (_) => _RecoveryTotpSetupDialog(
      accountJid: accountJid,
      currentPassword: currentPassword,
      totpConfigured: totpConfigured,
      allowPasswordPrompt: allowPasswordPrompt,
    ),
  );
}

Future<String?> showRecoveryPasswordPromptDialog(BuildContext context) {
  return showFadeScaleDialog<String>(
    context: context,
    builder: (_) => const _RecoveryPasswordPromptDialog(),
  );
}

class _AccountRecoverySettingsPageState
    extends State<AccountRecoverySettingsPage> {
  final _statusPasswordFormKey = GlobalKey<FormState>();
  final _statusPasswordController = TextEditingController();
  final _statusHeadingFocus = FocusNode();
  bool _focusStatusPassword = false;
  String? _currentPassword;
  String? _currentPasswordAccountJid;
  provisioning.RecoveryStatus? _status;
  String? _errorText;
  bool _loading = false;

  @override
  void didUpdateWidget(AccountRecoverySettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      _clearRecoveryPassword();
      _status = null;
      _errorText = null;
    }
  }

  @override
  void dispose() {
    _clearRecoveryPassword();
    _statusPasswordController.clear();
    _statusPasswordController.dispose();
    _statusHeadingFocus.dispose();
    super.dispose();
  }

  String get _accountJid => context.read<ProfileCubit>().state.jid;

  void _clearRecoveryPassword() {
    _currentPassword = null;
    _currentPasswordAccountJid = null;
  }

  void _rememberRecoveryPassword(String password) {
    _currentPassword = password;
    _currentPasswordAccountJid = _accountJid;
  }

  String? get _sessionRecoveryPassword {
    final password = _currentPassword;
    if (password == null) {
      return null;
    }
    if (_currentPasswordAccountJid != _accountJid) {
      _clearRecoveryPassword();
      return null;
    }
    return password;
  }

  Future<String?> _currentRecoveryPassword() async {
    final sessionPassword = _sessionRecoveryPassword;
    if (sessionPassword != null) {
      return sessionPassword;
    }
    final password = await showRecoveryPasswordPromptDialog(context);
    final trimmedPassword = password?.trim();
    if (!mounted || trimmedPassword == null || trimmedPassword.isEmpty) {
      return null;
    }
    return password;
  }

  Future<void> _submitStatusPassword() async {
    if (_loading) {
      return;
    }
    final form = _statusPasswordFormKey.currentState;
    if (form == null || !form.validateAndFocus()) {
      return;
    }
    final password = _statusPasswordController.text;
    await _loadStatus(password);
  }

  Future<void> _refreshStatus() async {
    final currentPassword = await _currentRecoveryPassword();
    if (!mounted || currentPassword == null) {
      return;
    }
    await _loadStatus(currentPassword);
  }

  Future<void> _loadStatus(String currentPassword) async {
    final focusScope = FocusScope.of(context);
    final origin = focusScope.focusedControlInTree;
    setState(() {
      _loading = true;
      _errorText = null;
    });
    try {
      final status = await context.read<SettingsCubit>().recoveryStatus(
        accountJid: _accountJid,
        password: currentPassword,
      );
      if (!mounted) {
        return;
      }
      _statusPasswordController.clear();
      setState(() {
        _rememberRecoveryPassword(currentPassword);
        _status = status;
      });
      if (focusScope.focusedControlInTree == origin) {
        _statusHeadingFocus.requestFocus();
      }
    } on provisioning.EmailProvisioningApiException catch (error) {
      if (!mounted) {
        return;
      }
      if (error is provisioning.EmailProvisioningApiRejectedException &&
          error.code == provisioning.EmailProvisioningApiErrorCode.authFailed) {
        _clearRecoveryPassword();
        _status = null;
        _focusStatusPassword = focusScope.focusedControlInTree == origin;
      }
      setState(() {
        _errorText = recoveryErrorText(context, error);
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _showEmailSetup({
    required bool recoveryEmailConfigured,
    String? currentRecoveryEmail,
  }) async {
    final currentPassword = await _currentRecoveryPassword();
    if (!mounted || currentPassword == null) {
      return;
    }
    final result = await _showRecoveryEmailSetupDialog(
      context,
      accountJid: _accountJid,
      currentPassword: currentPassword,
      currentRecoveryEmail: currentRecoveryEmail,
      recoveryEmailConfigured: recoveryEmailConfigured,
    );
    if (!mounted || result == null) {
      return;
    }
    _rememberRecoveryPassword(result.currentPassword);
    await _loadStatus(result.currentPassword);
  }

  Future<void> _showTotpSetup({required bool totpConfigured}) async {
    final currentPassword = await _currentRecoveryPassword();
    if (!mounted || currentPassword == null) {
      return;
    }
    final result = await _showRecoveryTotpSetupDialog(
      context,
      accountJid: _accountJid,
      currentPassword: currentPassword,
      totpConfigured: totpConfigured,
    );
    if (!mounted || result == null) {
      return;
    }
    _rememberRecoveryPassword(result.currentPassword);
    await _loadStatus(result.currentPassword);
  }

  @override
  Widget build(BuildContext context) {
    final accountJid = context.watch<ProfileCubit>().state.jid;
    final endpointConfig = context.watch<SettingsCubit>().state.endpointConfig;
    if (!endpointConfig.isAxiImDomain || !isAxiJid(accountJid)) {
      return const SizedBox.shrink();
    }
    final spacing = context.spacing;
    final status = _status;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: context.designMode.isRefined
              ? context.sizing.authFormMaxWidth
              : double.infinity,
        ),
        child: Padding(
          padding: context.designMode.isRefined
              ? EdgeInsets.symmetric(horizontal: spacing.s)
              : EdgeInsets.zero,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Focus(
                focusNode: _statusHeadingFocus,
                child: Semantics(
                  header: true,
                  child: Text(
                    AccountRecoverySettingsPage.title(context.l10n),
                    textAlign: context.designMode.isRefined
                        ? TextAlign.start
                        : TextAlign.center,
                    style: context.designMode.isRefined
                        ? context.textTheme.authTitle
                        : context.textTheme.h3,
                  ),
                ),
              ),
              SizedBox(height: spacing.s),
              Text(
                status == null
                    ? context.l10n.recoverySettingsPasswordDescription
                    : context.l10n.recoverySettingsDescription,
                textAlign: context.designMode.isRefined
                    ? TextAlign.start
                    : TextAlign.center,
                style: context.designMode.isRefined
                    ? context.textTheme.supporting
                    : context.textTheme.muted,
              ),
              SizedBox(
                height: context.designMode.isRefined ? spacing.l : spacing.m,
              ),
              if (status == null)
                _RecoveryStatusPasswordForm(
                  autofocus: widget.active && _focusStatusPassword,
                  formKey: _statusPasswordFormKey,
                  controller: _statusPasswordController,
                  errorText: _errorText,
                  loading: _loading,
                  onSubmit: _submitStatusPassword,
                )
              else ...[
                _RecoverySettingsMethodButton(
                  iconData: LucideIcons.mail,
                  title: context.l10n.recoveryEmailTitle,
                  value: status.recoveryEmailConfigured
                      ? status.maskedRecoveryEmail ??
                            context.l10n.recoveryEnabled
                      : context.l10n.recoveryNotSet,
                  actionIconData: status.recoveryEmailConfigured
                      ? LucideIcons.pencil
                      : LucideIcons.plus,
                  onPressed: () => _showEmailSetup(
                    recoveryEmailConfigured: status.recoveryEmailConfigured,
                    currentRecoveryEmail: status.recoveryEmail,
                  ),
                ),
                SizedBox(height: spacing.s),
                _RecoverySettingsMethodButton(
                  iconData: LucideIcons.smartphone,
                  title: context.l10n.recoveryTotpTitle,
                  value: status.totpConfigured
                      ? context.l10n.recoveryEnabled
                      : context.l10n.recoveryNotSet,
                  actionIconData: status.totpConfigured
                      ? LucideIcons.pencil
                      : LucideIcons.plus,
                  onPressed: () =>
                      _showTotpSetup(totpConfigured: status.totpConfigured),
                ),
              ],
              if (status != null) ...[
                SizedBox(height: spacing.s),
                _RecoverySettingsErrorText(errorText: _errorText),
                Align(
                  alignment: Alignment.center,
                  child: AxiButton.secondary(
                    loading: _loading,
                    onPressed: _loading ? null : _refreshStatus,
                    child: Text(context.l10n.commonRefresh),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RecoveryStatusPasswordForm extends StatelessWidget {
  const _RecoveryStatusPasswordForm({
    required this.formKey,
    required this.autofocus,
    required this.controller,
    required this.errorText,
    required this.loading,
    required this.onSubmit,
  });

  final GlobalKey<FormState> formKey;
  final bool autofocus;
  final TextEditingController controller;
  final String? errorText;
  final bool loading;
  final Future<void> Function() onSubmit;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Form(
      key: formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _RecoverySettingsErrorText(errorText: errorText),
          Padding(
            padding: context.designMode.isRefined
                ? EdgeInsets.zero
                : EdgeInsets.all(spacing.s),
            child: PasswordInput(
              maxLength: null,
              controller: controller,
              enabled: true,
              readOnly: loading,
              autofocus: autofocus,
              placeholder: context.l10n.authPasswordPlaceholder,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              onEditingComplete: () async => await onSubmit(),
            ),
          ),
          SizedBox(
            height: context.designMode.isRefined ? spacing.l : spacing.s,
          ),
          Padding(
            padding: context.designMode.isRefined
                ? EdgeInsets.zero
                : EdgeInsets.symmetric(horizontal: spacing.s),
            child: AxiButton.primary(
              widthBehavior: AxiButtonWidth.expand,
              loading: loading,
              onPressed: loading ? null : () async => await onSubmit(),
              child: Text(context.l10n.authVerifyPasswordAction),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecoverySettingsMethodButton extends StatelessWidget {
  const _RecoverySettingsMethodButton({
    required this.iconData,
    required this.title,
    required this.value,
    required this.actionIconData,
    required this.onPressed,
  });

  final IconData iconData;
  final String title;
  final String value;
  final IconData actionIconData;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    return AxiListButton(
      onPressed: onPressed,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(iconData, size: sizing.menuItemIconSize),
          SizedBox(width: spacing.s),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.textTheme.small),
                SizedBox(height: spacing.xs),
                Text(value, style: context.textTheme.muted),
              ],
            ),
          ),
          SizedBox(width: spacing.s),
          Icon(actionIconData, size: sizing.menuItemIconSize),
        ],
      ),
    );
  }
}

class _RecoveryMutationResult {
  const _RecoveryMutationResult({required this.currentPassword});

  final String currentPassword;
}

enum _RecoveryMutationOperation { save, remove }

class _RecoveryPasswordPromptDialog extends StatefulWidget {
  const _RecoveryPasswordPromptDialog();

  @override
  State<_RecoveryPasswordPromptDialog> createState() =>
      _RecoveryPasswordPromptDialogState();
}

class _RecoveryPasswordPromptDialogState
    extends State<_RecoveryPasswordPromptDialog> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _passwordController.clear();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    final form = _formKey.currentState;
    if (form == null || !form.validateAndFocus()) {
      return;
    }
    final password = _passwordController.text;
    _passwordController.clear();
    Navigator.of(context).pop(password);
  }

  @override
  Widget build(BuildContext context) {
    return AxiInputDialog(
      primaryButtonWidth: AxiButtonWidth.expand,
      title: Text(context.l10n.authPassword),
      callback: _submit,
      callbackText: context.l10n.authVerifyPasswordAction,
      content: Form(
        key: _formKey,
        child: PasswordInput(
          maxLength: null,
          controller: _passwordController,
          enabled: true,
          autofocus: false,
          placeholder: context.l10n.authPasswordPlaceholder,
          autofillHints: const [AutofillHints.password],
          textInputAction: TextInputAction.done,
          onEditingComplete: _submit,
        ),
      ),
    );
  }
}

class _RecoveryEmailSetupDialog extends StatefulWidget {
  const _RecoveryEmailSetupDialog({
    required this.accountJid,
    this.currentPassword,
    this.currentRecoveryEmail,
    required this.recoveryEmailConfigured,
    required this.allowPasswordPrompt,
  });

  final String accountJid;
  final String? currentPassword;
  final String? currentRecoveryEmail;
  final bool recoveryEmailConfigured;
  final bool allowPasswordPrompt;

  @override
  State<_RecoveryEmailSetupDialog> createState() =>
      _RecoveryEmailSetupDialogState();
}

class _RecoveryEmailSetupDialogState extends State<_RecoveryEmailSetupDialog> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _passwordFocusNode = FocusNode();
  final _emailFocusNode = FocusNode();
  final _codeFocusNode = FocusNode();
  bool _focusStep = false;
  late final TextEditingController _emailController;
  final _codeController = TextEditingController();
  String? _challenge;
  String? _errorText;
  bool _passwordOverrideRequired = false;
  _RecoveryMutationOperation? _operation;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(
      text: widget.recoveryEmailConfigured
          ? widget.currentRecoveryEmail ?? ''
          : '',
    );
  }

  @override
  void dispose() {
    _passwordController.clear();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    _emailFocusNode.dispose();
    _codeFocusNode.dispose();
    _emailController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  String get _password => _passwordOverrideRequired
      ? _passwordController.text
      : widget.currentPassword ?? _passwordController.text;

  void _handleApiError(provisioning.EmailProvisioningApiException error) {
    if (error is provisioning.EmailProvisioningApiRejectedException &&
        error.code == provisioning.EmailProvisioningApiErrorCode.authFailed &&
        widget.allowPasswordPrompt &&
        widget.currentPassword != null) {
      _passwordOverrideRequired = true;
    }
    _errorText = recoveryErrorText(context, error);
  }

  void _goBack() {
    if (_operation != null || _challenge == null) {
      return;
    }
    setState(() {
      _focusStep = true;
      _challenge = null;
      _codeController.clear();
      _errorText = null;
    });
    if (widget.allowPasswordPrompt &&
        (_passwordOverrideRequired || widget.currentPassword == null)) {
      _passwordFocusNode.requestFocus();
    } else {
      _emailFocusNode.requestFocus();
    }
  }

  Future<void> _submit() async {
    final focusScope = FocusScope.of(context);
    final origin = focusScope.focusedControlInTree;
    final form = _formKey.currentState;
    if (form == null || !form.validateAndFocus()) {
      return;
    }
    final password = _password;
    final recoveryEmail = _emailController.text;
    setState(() {
      _operation = _RecoveryMutationOperation.save;
      _errorText = null;
    });
    try {
      final challenge = _challenge;
      if (challenge == null) {
        final started = await context
            .read<SettingsCubit>()
            .startRecoveryEmailSetup(
              accountJid: widget.accountJid,
              password: password,
              recoveryEmail: recoveryEmail,
            );
        if (!mounted) {
          return;
        }
        setState(() {
          _focusStep = focusScope.focusedControlInTree == origin;
          _challenge = started?.challenge;
        });
        if (_focusStep && _challenge != null) {
          if (widget.allowPasswordPrompt && _passwordOverrideRequired) {
            _passwordFocusNode.requestFocus();
          } else {
            _codeFocusNode.requestFocus();
          }
        }
        return;
      }
      await context.read<SettingsCubit>().confirmRecoveryEmailSetup(
        accountJid: widget.accountJid,
        password: password,
        challenge: challenge,
        code: _codeController.text,
      );
      if (mounted) {
        Navigator.of(
          context,
        ).pop(_RecoveryMutationResult(currentPassword: password));
      }
    } on provisioning.EmailProvisioningApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _focusStep = focusScope.focusedControlInTree == origin;
        _handleApiError(error);
      });
      if (_focusStep && _passwordOverrideRequired) {
        _passwordFocusNode.requestFocus();
      }
    } finally {
      if (mounted) {
        setState(() {
          _operation = null;
        });
      }
    }
  }

  Future<void> _remove() async {
    final focusScope = FocusScope.of(context);
    final origin = focusScope.focusedControlInTree;
    if ((widget.currentPassword == null || _passwordOverrideRequired) &&
        _passwordController.text.isEmpty) {
      setState(() {
        _errorText = context.l10n.authPasswordRequired;
      });
      _passwordFocusNode.requestFocus();
      return;
    }
    final password = _password;
    setState(() {
      _operation = _RecoveryMutationOperation.remove;
      _errorText = null;
    });
    try {
      await context.read<SettingsCubit>().removeRecoveryEmail(
        accountJid: widget.accountJid,
        password: password,
      );
      if (mounted) {
        Navigator.of(
          context,
        ).pop(_RecoveryMutationResult(currentPassword: password));
      }
    } on provisioning.EmailProvisioningApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _focusStep = focusScope.focusedControlInTree == origin;
        _handleApiError(error);
      });
      if (_focusStep && _passwordOverrideRequired) {
        _passwordFocusNode.requestFocus();
      }
    } finally {
      if (mounted) {
        setState(() {
          _operation = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!context.watch<SettingsCubit>().state.endpointConfig.isAxiImDomain ||
        !isAxiJid(widget.accountJid)) {
      return const SizedBox.shrink();
    }
    final operation = _operation;
    return AxiInputDialog(
      primaryButtonWidth: AxiButtonWidth.expand,
      title: Text(context.l10n.recoveryEmailTitle),
      loading: operation == _RecoveryMutationOperation.save,
      callback: operation == null ? _submit : null,
      callbackText: _challenge == null
          ? context.l10n.recoverySendCodeAction
          : context.l10n.recoveryVerifyCodeAction,
      canPop: operation == null,
      actions: [
        if (_challenge != null)
          AxiButton.secondary(
            key: const ValueKey('recovery-email-back'),
            onPressed: operation == null ? _goBack : null,
            child: Text(context.l10n.commonBack),
          ),
        if (widget.recoveryEmailConfigured)
          AxiButton.destructive(
            key: const ValueKey('recovery-email-remove'),
            loading: operation == _RecoveryMutationOperation.remove,
            onPressed: operation == null ? _remove : null,
            child: Text(context.l10n.commonRemove),
          ),
      ],
      content: _RecoveryEmailSetupFields(
        autofocus: _focusStep,
        passwordFocusNode: _passwordFocusNode,
        emailFocusNode: _emailFocusNode,
        codeFocusNode: _codeFocusNode,
        onSubmit: operation == null ? _submit : null,
        formKey: _formKey,
        passwordController: _passwordController,
        emailController: _emailController,
        codeController: _codeController,
        challengeStarted: _challenge != null,
        showPasswordField:
            widget.allowPasswordPrompt &&
            (_passwordOverrideRequired ||
                (widget.currentPassword == null && _challenge == null)),
        errorText: _errorText,
        enabled: operation == null,
      ),
    );
  }
}

class _RecoveryEmailSetupFields extends StatelessWidget {
  const _RecoveryEmailSetupFields({
    required this.autofocus,
    required this.passwordFocusNode,
    required this.emailFocusNode,
    required this.codeFocusNode,
    required this.onSubmit,
    required this.formKey,
    required this.passwordController,
    required this.emailController,
    required this.codeController,
    required this.challengeStarted,
    required this.showPasswordField,
    required this.errorText,
    required this.enabled,
  });

  final bool autofocus;
  final FocusNode passwordFocusNode;
  final FocusNode emailFocusNode;
  final FocusNode codeFocusNode;
  final VoidCallback? onSubmit;
  final GlobalKey<FormState> formKey;
  final TextEditingController passwordController;
  final TextEditingController emailController;
  final TextEditingController codeController;
  final bool challengeStarted;
  final bool showPasswordField;
  final String? errorText;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Form(
      key: formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!challengeStarted) ...[
            if (showPasswordField) ...[
              _RecoverySettingsErrorText(errorText: errorText),
              PasswordInput(
                maxLength: null,
                focusNode: passwordFocusNode,
                autofocus: autofocus,
                enabled: true,
                readOnly: !enabled,
                controller: passwordController,
                placeholder: context.l10n.authPasswordPlaceholder,
                autofillHints: const [AutofillHints.password],
              ),
              SizedBox(height: spacing.s),
            ] else
              _RecoverySettingsErrorText(errorText: errorText),
            AxiTextFormField(
              focusNode: emailFocusNode,
              autofocus: autofocus && !showPasswordField,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => onSubmit?.call(),
              enabled: true,
              readOnly: !enabled,
              autocorrect: false,
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              label: context.l10n.recoveryEmailTitle,
              placeholder: context.designMode.isRefined
                  ? null
                  : Text(context.l10n.recoveryEmailPlaceholder),
              validator: (text) => text.trim().isEmpty
                  ? context.l10n.recoveryEmailRequired
                  : null,
            ),
          ] else ...[
            Text(
              context.l10n.recoveryEmailSetupCodeHint,
              style: context.textTheme.muted,
            ),
            SizedBox(height: spacing.s),
            if (showPasswordField) ...[
              _RecoverySettingsErrorText(errorText: errorText),
              PasswordInput(
                maxLength: null,
                focusNode: passwordFocusNode,
                autofocus: autofocus,
                enabled: true,
                readOnly: !enabled,
                controller: passwordController,
                placeholder: context.l10n.authPasswordPlaceholder,
                autofillHints: const [AutofillHints.password],
              ),
              SizedBox(height: spacing.s),
            ] else
              _RecoverySettingsErrorText(errorText: errorText),
            AxiOtpFormField(
              focusNode: codeFocusNode,
              autofocus: autofocus && !showPasswordField,
              onSubmitted: (_) => onSubmit?.call(),
              enabled: true,
              readOnly: !enabled,
              controller: codeController,
              validator: (text) {
                final value = text.trim();
                if (value.isEmpty) {
                  return context.l10n.recoveryCodeRequired;
                }
                if (value.length != AxiOtpFormField.defaultLength) {
                  return context.l10n.recoveryCodeIncomplete;
                }
                return null;
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _RecoveryTotpSetupDialog extends StatefulWidget {
  const _RecoveryTotpSetupDialog({
    required this.accountJid,
    this.currentPassword,
    required this.totpConfigured,
    required this.allowPasswordPrompt,
  });

  final String accountJid;
  final String? currentPassword;
  final bool totpConfigured;
  final bool allowPasswordPrompt;

  @override
  State<_RecoveryTotpSetupDialog> createState() =>
      _RecoveryTotpSetupDialogState();
}

class _RecoveryTotpSetupDialogState extends State<_RecoveryTotpSetupDialog> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _passwordFocusNode = FocusNode();
  final _instructionFocusNode = FocusNode();
  bool _focusStep = false;
  final _codeController = TextEditingController();
  provisioning.RecoveryTotpSetup? _setup;
  String? _errorText;
  bool _passwordOverrideRequired = false;
  _RecoveryMutationOperation? _operation;

  @override
  void dispose() {
    _passwordController.clear();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    _instructionFocusNode.dispose();
    _codeController.dispose();
    super.dispose();
  }

  String get _password => _passwordOverrideRequired
      ? _passwordController.text
      : widget.currentPassword ?? _passwordController.text;

  void _handleApiError(provisioning.EmailProvisioningApiException error) {
    if (error is provisioning.EmailProvisioningApiRejectedException &&
        error.code == provisioning.EmailProvisioningApiErrorCode.authFailed &&
        widget.allowPasswordPrompt &&
        widget.currentPassword != null) {
      _passwordOverrideRequired = true;
    }
    _errorText = recoveryErrorText(context, error);
  }

  void _goBack() {
    if (_operation != null || _setup == null) {
      return;
    }
    setState(() {
      _focusStep = true;
      _setup = null;
      _codeController.clear();
      _errorText = null;
    });
    if (widget.allowPasswordPrompt &&
        (_passwordOverrideRequired || widget.currentPassword == null)) {
      _passwordFocusNode.requestFocus();
    } else {
      _instructionFocusNode.requestFocus();
    }
  }

  Future<void> _submit() async {
    final focusScope = FocusScope.of(context);
    final origin = focusScope.focusedControlInTree;
    final form = _formKey.currentState;
    if (form == null || !form.validateAndFocus()) {
      return;
    }
    final password = _password;
    setState(() {
      _operation = _RecoveryMutationOperation.save;
      _errorText = null;
    });
    try {
      final setup = _setup;
      if (setup == null) {
        final started = await context
            .read<SettingsCubit>()
            .startRecoveryTotpSetup(
              accountJid: widget.accountJid,
              password: password,
            );
        if (!mounted) {
          return;
        }
        setState(() {
          _focusStep = focusScope.focusedControlInTree == origin;
          _setup = started;
        });
        if (_focusStep && _setup != null) {
          if (widget.allowPasswordPrompt && _passwordOverrideRequired) {
            _passwordFocusNode.requestFocus();
          } else {
            _instructionFocusNode.requestFocus();
          }
        }
        return;
      }
      await context.read<SettingsCubit>().confirmRecoveryTotpSetup(
        accountJid: widget.accountJid,
        password: password,
        challenge: setup.challenge,
        code: _codeController.text,
      );
      if (mounted) {
        Navigator.of(
          context,
        ).pop(_RecoveryMutationResult(currentPassword: password));
      }
    } on provisioning.EmailProvisioningApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _focusStep = focusScope.focusedControlInTree == origin;
        _handleApiError(error);
      });
      if (_focusStep && _passwordOverrideRequired) {
        _passwordFocusNode.requestFocus();
      }
    } finally {
      if (mounted) {
        setState(() {
          _operation = null;
        });
      }
    }
  }

  Future<void> _remove() async {
    final focusScope = FocusScope.of(context);
    final origin = focusScope.focusedControlInTree;
    if ((widget.currentPassword == null || _passwordOverrideRequired) &&
        _passwordController.text.isEmpty) {
      setState(() {
        _errorText = context.l10n.authPasswordRequired;
      });
      _passwordFocusNode.requestFocus();
      return;
    }
    final password = _password;
    setState(() {
      _operation = _RecoveryMutationOperation.remove;
      _errorText = null;
    });
    try {
      await context.read<SettingsCubit>().removeRecoveryTotp(
        accountJid: widget.accountJid,
        password: password,
      );
      if (mounted) {
        Navigator.of(
          context,
        ).pop(_RecoveryMutationResult(currentPassword: password));
      }
    } on provisioning.EmailProvisioningApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _focusStep = focusScope.focusedControlInTree == origin;
        _handleApiError(error);
      });
      if (_focusStep && _passwordOverrideRequired) {
        _passwordFocusNode.requestFocus();
      }
    } finally {
      if (mounted) {
        setState(() {
          _operation = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!context.watch<SettingsCubit>().state.endpointConfig.isAxiImDomain ||
        !isAxiJid(widget.accountJid)) {
      return const SizedBox.shrink();
    }
    final operation = _operation;
    return AxiInputDialog(
      primaryButtonWidth: AxiButtonWidth.expand,
      title: Text(context.l10n.recoveryTotpTitle),
      loading: operation == _RecoveryMutationOperation.save,
      callback: operation == null ? _submit : null,
      callbackText: _setup != null
          ? context.l10n.recoveryVerifyCodeAction
          : widget.totpConfigured
          ? context.l10n.recoveryCreateNewTotpAction
          : context.l10n.recoveryAddTotpAction,
      canPop: operation == null,
      actions: [
        if (_setup != null)
          AxiButton.secondary(
            key: const ValueKey('recovery-totp-back'),
            onPressed: operation == null ? _goBack : null,
            child: Text(context.l10n.commonBack),
          ),
        if (widget.totpConfigured)
          AxiButton.destructive(
            key: const ValueKey('recovery-totp-remove'),
            loading: operation == _RecoveryMutationOperation.remove,
            onPressed: operation == null ? _remove : null,
            child: Text(context.l10n.commonRemove),
          ),
      ],
      content: _RecoveryTotpSetupFields(
        autofocus: _focusStep,
        passwordFocusNode: _passwordFocusNode,
        instructionFocusNode: _instructionFocusNode,
        onSubmit: operation == null ? _submit : null,
        formKey: _formKey,
        passwordController: _passwordController,
        codeController: _codeController,
        setup: _setup,
        showPasswordField:
            widget.allowPasswordPrompt &&
            (_passwordOverrideRequired ||
                (widget.currentPassword == null && _setup == null)),
        errorText: _errorText,
        enabled: operation == null,
      ),
    );
  }
}

class _RecoveryTotpSetupFields extends StatelessWidget {
  const _RecoveryTotpSetupFields({
    required this.autofocus,
    required this.passwordFocusNode,
    required this.instructionFocusNode,
    required this.onSubmit,
    required this.formKey,
    required this.passwordController,
    required this.codeController,
    required this.setup,
    required this.showPasswordField,
    required this.errorText,
    required this.enabled,
  });

  final bool autofocus;
  final FocusNode passwordFocusNode;
  final FocusNode instructionFocusNode;
  final VoidCallback? onSubmit;
  final GlobalKey<FormState> formKey;
  final TextEditingController passwordController;
  final TextEditingController codeController;
  final provisioning.RecoveryTotpSetup? setup;
  final bool showPasswordField;
  final String? errorText;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final currentSetup = setup;
    return Form(
      key: formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (currentSetup == null)
            if (showPasswordField) ...[
              _RecoverySettingsErrorText(errorText: errorText),
              PasswordInput(
                maxLength: null,
                focusNode: passwordFocusNode,
                autofocus: autofocus,
                enabled: true,
                readOnly: !enabled,
                controller: passwordController,
                placeholder: context.l10n.authPasswordPlaceholder,
                autofillHints: const [AutofillHints.password],
              ),
            ] else ...[
              Focus(
                focusNode: instructionFocusNode,
                autofocus: autofocus,
                child: Text(
                  context.l10n.recoveryTotpSetupStartHint,
                  style: context.textTheme.muted,
                ),
              ),
              SizedBox(height: spacing.s),
              _RecoverySettingsErrorText(errorText: errorText),
            ]
          else ...[
            Focus(
              focusNode: instructionFocusNode,
              autofocus: autofocus && !showPasswordField,
              child: Text(
                context.l10n.recoveryTotpSetupHint,
                style: context.textTheme.muted,
              ),
            ),
            SizedBox(height: spacing.s),
            if (showPasswordField) ...[
              _RecoverySettingsErrorText(errorText: errorText),
              PasswordInput(
                maxLength: null,
                focusNode: passwordFocusNode,
                autofocus: autofocus,
                enabled: true,
                readOnly: !enabled,
                controller: passwordController,
                placeholder: context.l10n.authPasswordPlaceholder,
                autofillHints: const [AutofillHints.password],
              ),
              SizedBox(height: spacing.s),
            ],
            _RecoveryTotpQrCode(otpauthUri: currentSetup.otpauthUri),
            SizedBox(height: spacing.s),
            SelectableText(currentSetup.secret, style: context.textTheme.small),
            _RecoveryCopyButton(
              label: context.l10n.recoveryCopySecret,
              value: currentSetup.secret,
            ),
            SizedBox(height: spacing.s),
            if (!context.designMode.isRefined)
              SelectableText(
                currentSetup.otpauthUri,
                style: context.textTheme.muted,
              ),
            _RecoveryCopyButton(
              label: context.l10n.recoveryCopySetupUri,
              value: currentSetup.otpauthUri,
            ),
            SizedBox(height: spacing.s),
            if (!showPasswordField)
              _RecoverySettingsErrorText(errorText: errorText),
            AxiOtpFormField(
              onSubmitted: (_) => onSubmit?.call(),
              enabled: true,
              readOnly: !enabled,
              controller: codeController,
              validator: (text) {
                final value = text.trim();
                if (value.isEmpty) {
                  return context.l10n.recoveryCodeRequired;
                }
                if (value.length != AxiOtpFormField.defaultLength) {
                  return context.l10n.recoveryCodeIncomplete;
                }
                return null;
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _RecoveryCopyButton extends StatefulWidget {
  const _RecoveryCopyButton({required this.label, required this.value});

  final String label;
  final String value;

  @override
  State<_RecoveryCopyButton> createState() => _RecoveryCopyButtonState();
}

class _RecoveryCopyButtonState extends State<_RecoveryCopyButton> {
  bool _copying = false;
  bool _copied = false;

  Future<void> _copy() async {
    setState(() {
      _copying = true;
      _copied = false;
    });
    try {
      await Clipboard.setData(ClipboardData(text: widget.value));
      if (mounted) setState(() => _copied = true);
    } finally {
      if (mounted) setState(() => _copying = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AxiButton.outline(
        busy: _copying,
        onPressed: _copying ? null : _copy,
        child: Text(widget.label),
      ),
      if (_copied)
        Semantics(
          liveRegion: true,
          child: Text(
            context.l10n.chatCopySuccessMessage,
            style: context.textTheme.muted,
          ),
        ),
    ],
  );
}

class _RecoveryTotpQrCode extends StatelessWidget {
  const _RecoveryTotpQrCode({required this.otpauthUri});

  final String otpauthUri;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: context.designMode.isRefined
              ? context.sizing.authenticatorQrSize
              : context.sizing.profileHeaderCompactMaxWidth,
        ),
        child: AxiModalSurface(
          backgroundColor: colors.background,
          padding: EdgeInsets.all(context.spacing.s),
          child: AspectRatio(
            aspectRatio: 1,
            child: QrImageView(
              data: otpauthUri,
              padding: EdgeInsets.zero,
              backgroundColor: colors.background,
              eyeStyle: QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: colors.foreground,
              ),
              dataModuleStyle: QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: colors.foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecoverySettingsErrorText extends StatelessWidget {
  const _RecoverySettingsErrorText({required this.errorText});

  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final value = errorText?.trim();
    if (value == null || value.isEmpty) {
      return const SizedBox.shrink();
    }
    final spacing = context.spacing;
    return Padding(
      padding: EdgeInsets.only(bottom: spacing.s),
      child: Semantics(
        liveRegion: true,
        child: Text(
          value,
          style: context.textTheme.small.copyWith(
            color: context.colorScheme.destructive,
          ),
        ),
      ),
    );
  }
}
