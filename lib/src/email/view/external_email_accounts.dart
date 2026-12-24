// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/common/env.dart';
import 'package:axichat/src/common/ui/history_import_sheet.dart';
import 'package:axichat/src/common/ui/linked_account_pages.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/email/models/email_account.dart';
import 'package:axichat/src/email/models/email_provider.dart';
import 'package:axichat/src/email/util/email_header_safety.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ExternalEmailAccountsPage extends StatefulWidget {
  const ExternalEmailAccountsPage({
    super.key,
    this.initialAddress,
    this.pageBuilder,
  });

  final Widget Function(String title, Widget body, VoidCallback? onBack)?
  pageBuilder;
  final String? initialAddress;

  @override
  State<ExternalEmailAccountsPage> createState() =>
      _ExternalEmailAccountsPageState();
}

class _ExternalEmailAccountsPageState extends State<ExternalEmailAccountsPage> {
  late String? _selectedAddress = widget.initialAddress;
  bool _addingAccount = false;
  ExternalEmailProvider? _selectedProvider;

  void _showList() {
    setState(() {
      _addingAccount = false;
      _selectedAddress = null;
      _selectedProvider = null;
    });
  }

  void _showProviders() {
    setState(() {
      _addingAccount = true;
      _selectedAddress = null;
      _selectedProvider = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthenticationCubit, AuthenticationState>(
      builder: (context, state) {
        final management = switch (state) {
          AuthenticationComplete(:final externalEmailAccounts) =>
            externalEmailAccounts,
          _ => const ExternalEmailAccountManagementState(),
        };
        final selectedAddress = _selectedAddress;
        final selectedAccount = selectedAddress == null
            ? null
            : management.accounts.accountFor(selectedAddress);
        final pageBuilder = widget.pageBuilder;
        final list = Padding(
          padding: .symmetric(horizontal: context.spacing.m),
          child: _ExternalEmailAccountList(
            showTitle: pageBuilder == null,
            management: management,
            onAdd: _showProviders,
            onEdit: (account) =>
                setState(() => _selectedAddress = account.address),
          ),
        );
        final providers = _addingAccount
            ? _EmailProviderPicker(
                showTitle: pageBuilder == null,
                onSelected: (provider) =>
                    setState(() => _selectedProvider = provider),
                onCancel: _showList,
              )
            : null;
        final provider = _addingAccount
            ? _selectedProvider
            : selectedAccount?.settings.provider;
        final formTitle = selectedAccount == null
            ? context.l10n.externalEmailAccountAdd
            : context.l10n.externalEmailAccountUpdatePassword;
        final form = provider == null
            ? null
            : _ExternalEmailAccountForm(
                key: ValueKey<String?>(selectedAddress),
                title: pageBuilder == null ? formTitle : null,
                initialProvider: provider,
                account: selectedAccount,
                management: management,
                onClose: _showList,
              );
        if (pageBuilder == null) return form ?? providers ?? list;
        final onBack = _addingAccount && form != null
            ? _showProviders
            : _showList;
        return LinkedAccountPages(
          list: pageBuilder(
            context.l10n.externalEmailAccountsTitle,
            list,
            null,
          ),
          providers: providers == null
              ? null
              : pageBuilder(
                  context.l10n.emailChooseProvider,
                  providers,
                  _showList,
                ),
          form: form == null ? null : pageBuilder(formTitle, form, onBack),
          onBack: onBack,
        );
      },
    );
  }
}

class _ExternalEmailAccountList extends StatelessWidget {
  const _ExternalEmailAccountList({
    required this.showTitle,
    required this.management,
    required this.onAdd,
    required this.onEdit,
  });

  final bool showTitle;
  final ExternalEmailAccountManagementState management;
  final VoidCallback onAdd;
  final ValueChanged<ExternalEmailAccountSummary> onEdit;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    return Column(
      crossAxisAlignment: .stretch,
      spacing: spacing.m,
      children: [
        if (showTitle)
          Text(
            context.l10n.externalEmailAccountsTitle,
            style: context.textTheme.pageTitle,
          ),
        if (management.accounts.accounts.isEmpty)
          AxiSelectionArea(
            child: Text(
              context.l10n.externalEmailAccountsDescription,
              style: context.textTheme.supporting,
            ),
          )
        else
          Column(
            crossAxisAlignment: .stretch,
            spacing: spacing.xs,
            children: [
              for (final account in management.accounts.accounts)
                AxiListButton(
                  leading: _EmailProviderIcon(
                    provider: account.settings.provider,
                  ),
                  trailing: Icon(
                    LucideIcons.chevronRight,
                    size: sizing.menuItemIconSize,
                    color: context.colorScheme.mutedForeground,
                  ),
                  onPressed:
                      management.action == ExternalEmailAccountAction.idle
                      ? () => onEdit(account)
                      : null,
                  child: AxiAccountStatusLabel(
                    address: account.address,
                    status: _ExternalEmailAccountStatusChip(
                      status: account.status,
                    ),
                  ),
                ),
            ],
          ),
        if (management.failure case final failure?)
          Semantics(
            liveRegion: true,
            child: Text(
              failure.resolve(context.l10n),
              style: context.textTheme.error,
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AxiButton.primary(
            leading: Icon(LucideIcons.plus, size: sizing.menuItemIconSize),
            widthBehavior: context.isMobilePlatform
                ? AxiButtonWidth.expand
                : AxiButtonWidth.fit,
            onPressed: management.action == ExternalEmailAccountAction.idle
                ? onAdd
                : null,
            child: Text(context.l10n.commonConnect),
          ),
        ),
        AxiSelectionArea(
          child: Column(
            crossAxisAlignment: .start,
            spacing: spacing.xs,
            children: [
              Text(
                context.l10n.externalEmailAccountsDeviceNotice,
                style: context.textTheme.supporting,
              ),
              Text(
                context.l10n.linkedAccountsPushNotice,
                style: context.textTheme.supporting,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ExternalEmailAccountStatusChip extends StatelessWidget {
  const _ExternalEmailAccountStatusChip({required this.status});

  final ExternalEmailAccountStatus status;

  @override
  Widget build(BuildContext context) {
    return AxiStatusChip(
      label: status.label(context.l10n),
      maxLines: null,
      tone: switch (status) {
        ExternalEmailAccountStatus.connected => AxiStatusChipTone.success,
        ExternalEmailAccountStatus.authenticationRequired =>
          AxiStatusChipTone.warning,
        ExternalEmailAccountStatus.error => AxiStatusChipTone.error,
        ExternalEmailAccountStatus.connecting => AxiStatusChipTone.info,
        ExternalEmailAccountStatus.configured ||
        ExternalEmailAccountStatus.offline => AxiStatusChipTone.neutral,
      },
    );
  }
}

class _EmailProviderPicker extends StatelessWidget {
  const _EmailProviderPicker({
    required this.showTitle,
    required this.onSelected,
    required this.onCancel,
  });

  final bool showTitle;
  final ValueChanged<ExternalEmailProvider> onSelected;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Padding(
      padding: .symmetric(horizontal: spacing.m),
      child: Column(
        crossAxisAlignment: .stretch,
        spacing: spacing.xs,
        children: [
          if (showTitle)
            Padding(
              padding: .only(bottom: spacing.m),
              child: Text(
                context.l10n.emailChooseProvider,
                style: context.textTheme.pageTitle,
              ),
            ),
          _EmailSetupColumns(
            runSpacing: spacing.xs,
            children: [
              for (final option in ExternalEmailProvider.values)
                AxiListButton(
                  onPressed: () => onSelected(option),
                  leading: _EmailProviderIcon(provider: option),
                  trailing: Icon(
                    LucideIcons.chevronRight,
                    size: context.sizing.menuItemIconSize,
                    color: context.colorScheme.mutedForeground,
                  ),
                  child: Text(
                    option.setupLabel(context.l10n),
                    style: context.textTheme.accountLabel,
                  ),
                ),
            ],
          ),
          SizedBox(height: spacing.s),
          AxiFormActions(
            primaryAction: AxiButton.secondary(
              onPressed: onCancel,
              child: Text(context.l10n.commonCancel),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExternalEmailAccountForm extends StatefulWidget {
  const _ExternalEmailAccountForm({
    required this.account,
    required this.management,
    required this.onClose,
    required this.title,
    required this.initialProvider,
    super.key,
  });

  final String? title;
  final ExternalEmailProvider initialProvider;
  final ExternalEmailAccountSummary? account;
  final ExternalEmailAccountManagementState management;
  final VoidCallback onClose;

  @override
  State<_ExternalEmailAccountForm> createState() =>
      _ExternalEmailAccountFormState();
}

class _ExternalEmailAccountFormState extends State<_ExternalEmailAccountForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _addressController;
  final FocusNode _addressFocusNode = FocusNode();
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _passwordFocusNode = FocusNode();
  Future<bool?>? _operation;
  bool _failed = false;
  late ExternalEmailProvider _provider;
  ExternalEmailSetupMode _setupMode = ExternalEmailSetupMode.manual;
  bool _advanced = false;
  final _imapHost = TextEditingController();
  final _imapPort = TextEditingController(text: '993');
  final _imapUser = TextEditingController();
  final _smtpHost = TextEditingController();
  final _smtpPort = TextEditingController(text: '465');
  final _smtpUser = TextEditingController();
  final _smtpPassword = TextEditingController();
  EmailServerSecurity _imapSecurity = EmailServerSecurity.tls;
  EmailServerSecurity _smtpSecurity = EmailServerSecurity.tls;
  bool _sharedCredentials = true;
  ExternalEmailAccountFailure? _validationFailure;

  void _applySettings(ExternalEmailSettings settings) {
    _setupMode = settings.mode;
    _sharedCredentials = settings.sharedCredentials;
    if (settings.incoming case final incoming?) {
      _imapHost.text = incoming.host;
      _imapPort.text = incoming.port.toString();
      _imapUser.text = incoming.username;
      _imapSecurity = incoming.security;
    }
    if (settings.outgoing case final outgoing?) {
      _smtpHost.text = outgoing.host;
      _smtpPort.text = outgoing.port.toString();
      _smtpUser.text = outgoing.username;
      _smtpSecurity = outgoing.security;
    }
  }

  void _useProviderDefaults(ExternalEmailProvider provider) {
    _provider = provider;
    _setupMode = provider == ExternalEmailProvider.other
        ? ExternalEmailSetupMode.manual
        : ExternalEmailSetupMode.preset;
    _advanced = _setupMode == ExternalEmailSetupMode.manual;
  }

  void _selectProvider(ExternalEmailProvider provider) {
    _addressFocusNode.unfocus();
    setState(() {
      _useProviderDefaults(provider);
      _passwordController.clear();
      _smtpPassword.clear();
      _imapHost.clear();
      _smtpHost.clear();
      _imapUser.clear();
      _smtpUser.clear();
      _imapPort.text = '993';
      _smtpPort.text = '465';
      _imapSecurity = EmailServerSecurity.tls;
      _smtpSecurity = EmailServerSecurity.tls;
      _sharedCredentials = true;
      _validationFailure = null;
    });
  }

  bool get _canCorrectAddress =>
      _creatingAccount ||
      widget.account!.status ==
          ExternalEmailAccountStatus.authenticationRequired ||
      widget.account!.status == ExternalEmailAccountStatus.error;

  bool get _creatingAccount =>
      widget.account == null ||
      !sameNormalizedAddressValue(
        widget.account!.address,
        _addressController.text,
      );

  ExternalEmailSettings _settings() {
    final provider = _provider;
    switch (_setupMode) {
      case ExternalEmailSetupMode.preset:
        final saved = widget.account?.settings;
        if (!_creatingAccount &&
            saved != null &&
            saved.provider == provider &&
            saved.mode == ExternalEmailSetupMode.preset) {
          return saved;
        }
        return provider.settingsFor(_addressController.text);
      case ExternalEmailSetupMode.manual:
        final imapPort = int.tryParse(_imapPort.text);
        final smtpPort = int.tryParse(_smtpPort.text);
        if (imapPort == null || smtpPort == null) {
          throw ExternalEmailAccountFailure.invalidSettings;
        }
        return ExternalEmailSettings(
          provider: provider,
          mode: _setupMode,
          sharedCredentials: _sharedCredentials,
          incoming: EmailServerSettings(
            host: _imapHost.text,
            port: imapPort,
            security: _imapSecurity,
            username: _imapUser.text,
          ),
          outgoing: EmailServerSettings(
            host: _smtpHost.text,
            port: smtpPort,
            security: _smtpSecurity,
            username: _smtpUser.text,
          ),
        );
    }
  }

  void _changeMode(ExternalEmailSetupMode mode) {
    try {
      if (mode == ExternalEmailSetupMode.manual &&
          _setupMode == ExternalEmailSetupMode.preset) {
        _applySettings(_settings());
      }
      setState(() {
        _setupMode = mode;
        _validationFailure = null;
      });
    } on ExternalEmailAccountFailure catch (failure) {
      setState(() => _validationFailure = failure);
    }
  }

  bool get _busy =>
      _operation != null ||
      widget.management.action != ExternalEmailAccountAction.idle;

  @override
  void initState() {
    super.initState();
    _addressController = TextEditingController(text: widget.account?.address);
    if (widget.account case final account?) {
      _provider = account.settings.provider;
      _applySettings(account.settings);
      _advanced = _setupMode == ExternalEmailSetupMode.manual;
      if (!_provider.acceptsAddressDomain(account.address)) {
        _useProviderDefaults(ExternalEmailProvider.other);
      }
    } else {
      _useProviderDefaults(widget.initialProvider);
    }
  }

  @override
  void dispose() {
    _addressController.dispose();
    _addressFocusNode.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    for (final controller in [
      _imapHost,
      _imapPort,
      _imapUser,
      _smtpHost,
      _smtpPort,
      _smtpUser,
      _smtpPassword,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _addressError(String value) {
    final address = normalizedAddressValue(value);
    if (address == null || !address.isValidEmailAddress) return null;
    if (_creatingAccount && isAxiImAccountAddress(address)) {
      return context.l10n.linkedAxiImAccountError;
    }
    final provider = _provider;
    if (ExternalEmailProvider.isMicrosoftAddress(address) ||
        provider.acceptsAddressDomain(address)) {
      return null;
    }
    return context.l10n.emailPresetDomainError(
      addressDomainPart(address)!,
      provider.label(context.l10n),
    );
  }

  String? _validateAddressSyntax(String value) {
    final address = normalizedAddressValue(value);
    if (address == null || !address.isValidEmailAddress) {
      return context.l10n.externalEmailAccountInvalidAddress;
    }
    return null;
  }

  String? _validatePassword(String value) {
    if (value.isEmpty) {
      return context.l10n.externalEmailAccountMissingPassword;
    }
    return null;
  }

  Future<void> _save() async {
    if (_busy ||
        _addressError(_addressController.text) != null ||
        _formKey.currentState?.validateAndFocus() != true) {
      return;
    }
    final ExternalEmailSettings settings;
    try {
      settings = _settings();
      settings.configuration(
        password: _passwordController.text,
        outgoingPassword: _smtpPassword.text,
      );
    } on ExternalEmailAccountFailure catch (failure) {
      setState(() => _validationFailure = failure);
      return;
    }
    final operation = _creatingAccount
        ? context.read<AuthenticationCubit>().connectExternalEmailAccount(
            correctingAddress: widget.account?.address,
            address: _addressController.text,
            appPassword: _passwordController.text,
            settings: settings,
            outgoingPassword: _smtpPassword.text,
          )
        : context
              .read<AuthenticationCubit>()
              .updateExternalEmailAccountPassword(
                address: widget.account!.address,
                appPassword: _passwordController.text,
                settings: settings,
                outgoingPassword: _smtpPassword.text,
              );
    setState(() {
      _operation = operation;
      _validationFailure = null;
      _failed = false;
    });
    try {
      final success = await operation;
      if (!mounted) return;
      if (success) {
        widget.onClose();
      } else {
        setState(() => _failed = true);
      }
    } finally {
      if (mounted) setState(() => _operation = null);
    }
  }

  Future<void> _remove() async {
    if (_busy) return;
    final operation = _confirmRemoval();
    setState(() {
      _operation = operation;
      _validationFailure = null;
      _failed = false;
    });
    try {
      final success = await operation;
      if (!mounted) return;
      if (success == true) {
        widget.onClose();
      } else if (success == false) {
        setState(() => _failed = true);
      }
    } finally {
      if (mounted) setState(() => _operation = null);
    }
  }

  Future<bool?> _confirmRemoval() async {
    final account = widget.account;
    if (account == null) return null;
    final confirmed = await confirm(
      context,
      title: context.l10n.externalEmailAccountRemoveTitle,
      message: context.l10n.externalEmailAccountRemoveMessage(account.address),
      confirmLabel: context.l10n.commonRemove,
    );
    if (confirmed != true || !mounted) return null;
    return context.read<AuthenticationCubit>().removeExternalEmailAccount(
      account.address,
    );
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final action = widget.management.action;
    final actionAddress = widget.management.actionAddress;
    final provider = _provider;
    final passwordLabel = provider == ExternalEmailProvider.gmail
        ? context.l10n.externalEmailAccountAppPasswordLabel
        : context.l10n.authPassword;
    return Column(
      crossAxisAlignment: .stretch,
      spacing: spacing.m,
      children: [
        Padding(
          padding: .symmetric(horizontal: spacing.m),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: .stretch,
              spacing: spacing.m,
              children: [
                if (widget.title case final title?)
                  Text(title, style: context.textTheme.pageTitle),
                AxiDropdown<ExternalEmailProvider>(
                  widthBehavior: AxiButtonWidth.expand,
                  buttonSize: AxiButtonSize.regular,
                  value: provider,
                  semanticLabel: context.l10n.emailChooseProvider,
                  selectedBuilder: (context, value) => Row(
                    children: [
                      _EmailProviderIcon(provider: value),
                      SizedBox(width: context.spacing.s),
                      Flexible(child: Text(value.setupLabel(context.l10n))),
                    ],
                  ),
                  options: [
                    for (final option in ExternalEmailProvider.values)
                      AxiDropdownOption(
                        value: option,
                        label: option.setupLabel(context.l10n),
                        leading: _EmailProviderIcon(provider: option),
                      ),
                  ],
                  onChanged: _busy ? null : _selectProvider,
                ),
                if (provider == ExternalEmailProvider.microsoft)
                  _EmailProviderInstructions(provider: provider),
                if (provider != ExternalEmailProvider.microsoft) ...[
                  _ExternalEmailAccountFieldLabel(
                    label: context.l10n.externalEmailAccountAddressLabel,
                    child: AddressAutocompleteField(
                      key: ValueKey(provider),
                      variant: AxiInputVariant.outlined,
                      controller: _addressController,
                      focusNode: _addressFocusNode,
                      knownAddresses: const [],
                      suggestionDomains: provider.addressDomainSuggestions
                          .toSet(),
                      preferredDomains: provider.addressDomainSuggestions,
                      semanticsLabel:
                          context.l10n.externalEmailAccountAddressLabel,
                      readOnly: !_canCorrectAddress || _busy,
                      textInputAction: .next,
                      onSubmitted: _busy
                          ? null
                          : (_) => _passwordFocusNode.requestFocus(),
                      error: _addressError(_addressController.text),
                      validator: _validateAddressSyntax,
                      onChanged: (_) => setState(() {
                        if (_validationFailure ==
                            ExternalEmailAccountFailure.invalidAddress) {
                          _validationFailure = null;
                        }
                      }),
                      autofillHints: const <String>[AutofillHints.username],
                    ),
                  ),
                  if (widget.account case final account? when !_creatingAccount)
                    AxiAccountConnectionDetails(
                      status: _ExternalEmailAccountStatusChip(
                        status: account.status,
                      ),
                      guidance: account.connectionGuidance(context.l10n),
                    ),
                  if (_creatingAccount && widget.account != null)
                    Text(
                      context.l10n.historyCorrectAccountAddress,
                      style: context.textTheme.muted,
                    ),
                  if (ExternalEmailProvider.isMicrosoftAddress(
                    _addressController.text,
                  ))
                    Text(
                      context.l10n.emailProviderMicrosoftUnsupported,
                      style: context.textTheme.small,
                    )
                  else ...[
                    _EmailProviderInstructions(provider: provider),
                    _ExternalEmailAccountFieldLabel(
                      label: passwordLabel,
                      child: PasswordInput(
                        key: ValueKey(provider),
                        showLabel: false,
                        controller: _passwordController,
                        focusNode: _passwordFocusNode,
                        semanticsLabel: passwordLabel,

                        autofocus: false,
                        readOnly: _busy,
                        textInputAction: .done,
                        confirmValidator: _validatePassword,
                        autofillHints: const <String>[AutofillHints.password],
                        onSubmitted: _busy ? null : (_) => _save(),
                      ),
                    ),
                    AxiDisclosureButton(
                      label: context.l10n.emailAdvancedSettings,
                      expanded: _advanced,
                      onPressed: _busy
                          ? null
                          : () => setState(() => _advanced = !_advanced),
                    ),
                    if (_advanced) ...[
                      if (provider != ExternalEmailProvider.other)
                        AxiDropdown<ExternalEmailSetupMode>(
                          widthBehavior: AxiButtonWidth.expand,
                          buttonSize: AxiButtonSize.regular,
                          value: _setupMode,
                          semanticLabel: context.l10n.emailServerSettings,
                          options: [
                            for (final mode in ExternalEmailSetupMode.values)
                              AxiDropdownOption(
                                value: mode,
                                label: mode.label(context.l10n),
                              ),
                          ],
                          onChanged: _busy ? null : _changeMode,
                        ),
                      if (_setupMode == ExternalEmailSetupMode.manual) ...[
                        _EmailSetupColumns(
                          runSpacing: spacing.l,
                          children: [
                            _EmailServerFields(
                              title: context.l10n.emailIncomingServer,
                              host: _imapHost,
                              port: _imapPort,
                              username: _imapUser,
                              security: _imapSecurity,
                              busy: _busy,
                              onSecurity: (value) =>
                                  setState(() => _imapSecurity = value),
                            ),
                            _EmailServerFields(
                              title: context.l10n.emailOutgoingServer,
                              host: _smtpHost,
                              port: _smtpPort,
                              username: _smtpUser,
                              security: _smtpSecurity,
                              busy: _busy,
                              onSecurity: (value) =>
                                  setState(() => _smtpSecurity = value),
                            ),
                          ],
                        ),
                        AxiCheckboxFormField(
                          key: ValueKey(_sharedCredentials),
                          initialValue: _sharedCredentials,
                          enabled: !_busy,
                          inputLabel: Text(context.l10n.emailSameCredentials),
                          onChanged: (value) =>
                              setState(() => _sharedCredentials = value),
                        ),
                        if (!_sharedCredentials)
                          PasswordInput(
                            controller: _smtpPassword,
                            readOnly: _busy,
                            placeholder: context.l10n.emailOutgoingPassword,
                            semanticsLabel: context.l10n.emailOutgoingPassword,
                            confirmValidator: (value) => value.isEmpty
                                ? context.l10n.emailSetupMissingOutgoingPassword
                                : null,
                          ),
                      ],
                    ],
                  ],
                ],
                if (_validationFailure case final failure?)
                  Text(
                    failure.resolve(context.l10n),
                    style: context.textTheme.error,
                  ),
                if (_failed ||
                    widget.management.failure ==
                        ExternalEmailAccountFailure.recoveryRequired)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      context.l10n.emailAccountFailure(
                        provider.label(context.l10n),
                        _addressController.text,
                        widget.management.failure?.resolve(context.l10n) ??
                            context.l10n.authGenericError,
                      ),
                      style: context.textTheme.error,
                    ),
                  ),
                AxiFormActions(
                  primaryAction: AxiButton.primary(
                    widthBehavior: context.dialogSubmitWidth,
                    loading:
                        (action == ExternalEmailAccountAction.connecting ||
                            action ==
                                ExternalEmailAccountAction.updatingPassword) &&
                        actionAddress ==
                            normalizedAddressValue(_addressController.text),
                    onPressed:
                        _busy ||
                            _addressError(_addressController.text) != null ||
                            provider == ExternalEmailProvider.microsoft ||
                            ExternalEmailProvider.isMicrosoftAddress(
                              _addressController.text,
                            )
                        ? null
                        : _save,
                    child: Text(
                      _creatingAccount
                          ? context.l10n.commonConnect
                          : context.l10n.commonSave,
                    ),
                  ),
                  children: [
                    AxiButton.secondary(
                      widthBehavior: context.isMobilePlatform
                          ? AxiButtonWidth.expand
                          : AxiButtonWidth.fit,
                      onPressed: _busy ? null : widget.onClose,
                      child: Text(context.l10n.commonCancel),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (widget.account case final account?) ...[
          AxiListButton(
            leading: Icon(
              LucideIcons.user,
              size: context.sizing.menuItemIconSize,
            ),
            trailing: Icon(
              LucideIcons.chevronRight,
              size: context.sizing.menuItemIconSize,
            ),
            onPressed: _busy
                ? null
                : () =>
                      showLinkedEmailSenderNameDialog(context, account.address),
            child: Text(context.l10n.settingsEmailSenderDisplayName),
          ),
          AxiListButton(
            leading: Icon(
              LucideIcons.history,
              size: context.sizing.menuItemIconSize,
            ),
            trailing: Icon(
              LucideIcons.chevronRight,
              size: context.sizing.menuItemIconSize,
            ),
            onPressed: _busy
                ? null
                : () => showHistoryImport(
                    context,
                    source: HistorySource(
                      MessageTransport.email,
                      account.address,
                    ),
                  ),
            child: Text(context.l10n.historyImportTitle),
          ),
          ShadSeparator.horizontal(
            thickness: context.borderSide.width,
            color: context.borderSide.color,
          ),
          Padding(
            padding: .symmetric(horizontal: spacing.m),
            child: Align(
              alignment: Alignment.centerRight,
              child: AxiButton.destructiveGhost(
                loading:
                    action == ExternalEmailAccountAction.removing &&
                    actionAddress == account.address,
                onPressed: _busy ? null : _remove,
                child: Text(context.l10n.commonRemove),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

Future<void> showLinkedEmailSenderNameDialog(
  BuildContext context,
  String address,
) {
  final dialog = BlocProvider.value(
    value: context.read<AuthenticationCubit>(),
    child: _LinkedEmailSenderNameDialog(address: address),
  );
  return showFadeScaleDialog<void>(context: context, builder: (_) => dialog);
}

enum _SenderNameReadStatus {
  loading,
  refreshing,
  readFailed,
  ready,
  saveUnconfirmed,
  reconciled;

  bool get isReading => this == loading || this == refreshing;
  bool get canSave => this == ready || this == reconciled;
}

class _LinkedEmailSenderNameDialog extends StatefulWidget {
  const _LinkedEmailSenderNameDialog({required this.address});

  final String address;

  @override
  State<_LinkedEmailSenderNameDialog> createState() =>
      _LinkedEmailSenderNameDialogState();
}

class _LinkedEmailSenderNameDialogState
    extends State<_LinkedEmailSenderNameDialog> {
  TextEditingController? _nameController;
  final _formKey = GlobalKey<FormState>();
  Future<bool>? _submission;
  String? _confirmedName;
  _SenderNameReadStatus _readStatus = _SenderNameReadStatus.loading;

  @override
  void initState() {
    super.initState();
    _readName();
  }

  @override
  void dispose() {
    _nameController?.dispose();
    super.dispose();
  }

  String? _validateName(String? value) {
    if (!isEmailSenderDisplayNameWithinLimit(value)) {
      return context.l10n.settingsEmailSenderDisplayNameTooLong(
        emailHeaderMaxBytes,
        context.l10n.commonFileSizeUnitBytes,
      );
    }
    if (value != null &&
        value.trim().isNotEmpty &&
        sanitizeEmailSenderDisplayName(value) == null) {
      return context.l10n.settingsEmailSenderDisplayNameInvalid;
    }
    return null;
  }

  Future<void> _readName() async {
    try {
      final name = await context
          .read<AuthenticationCubit>()
          .readExternalEmailSenderName(widget.address);
      if (!mounted) return;
      setState(() {
        _readStatus = _nameController == null
            ? _SenderNameReadStatus.ready
            : _SenderNameReadStatus.reconciled;
        _nameController ??= TextEditingController(text: name);
        _confirmedName = name;
      });
    } on ExternalEmailAccountFailure {
      if (!mounted) return;
      setState(() => _readStatus = _SenderNameReadStatus.readFailed);
    }
  }

  void _refreshName() {
    if (_readStatus.isReading || _submission != null) {
      return;
    }
    setState(() => _readStatus = _SenderNameReadStatus.refreshing);
    _readName();
  }

  Future<void> _save() async {
    final controller = _nameController;
    if (_submission != null ||
        !_readStatus.canSave ||
        controller == null ||
        _formKey.currentState?.validate() != true) {
      return;
    }
    final name = sanitizeEmailSenderDisplayName(controller.text);
    if (name == _confirmedName) {
      await closeSheetWithKeyboardDismiss(
        context,
        () => Navigator.of(context).maybePop(),
      );
      return;
    }
    final save = context
        .read<AuthenticationCubit>()
        .updateExternalEmailSenderName(
          address: widget.address,
          displayName: name,
        );
    setState(() {
      _submission = save;
    });
    try {
      final saved = await save;
      if (!mounted) return;
      if (saved) {
        if (ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).pop();
        }
      } else {
        setState(() => _readStatus = _SenderNameReadStatus.saveUnconfirmed);
      }
    } finally {
      if (mounted) setState(() => _submission = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocSelector<AuthenticationCubit, AuthenticationState, bool>(
      selector: (state) => switch (state) {
        AuthenticationComplete(:final externalEmailAccounts) =>
          externalEmailAccounts.action ==
                  ExternalEmailAccountAction.updatingSenderName &&
              sameNormalizedAddressValue(
                externalEmailAccounts.actionAddress,
                widget.address,
              ) &&
              externalEmailAccounts.failure ==
                  ExternalEmailAccountFailure.recoveryRequired,
        _ => false,
      },
      builder: (context, recoveryRequired) {
        final canDismiss = _submission == null || recoveryRequired;
        final canEdit = _submission == null && _readStatus.canSave;
        final feedback = recoveryRequired
            ? l10n.emailSetupRecoveryRequired
            : switch (_readStatus) {
                _SenderNameReadStatus.readFailed =>
                  l10n.settingsEmailSenderDisplayNameReadFailure,
                _SenderNameReadStatus.saveUnconfirmed =>
                  l10n.settingsEmailSenderDisplayNameUnconfirmed,
                _ => null,
              };
        final controller = _nameController;
        final refreshAction =
            _readStatus == _SenderNameReadStatus.readFailed ||
            _readStatus == _SenderNameReadStatus.saveUnconfirmed ||
            _readStatus == _SenderNameReadStatus.refreshing;
        return AxiDialog(
          canPop: canDismiss,
          title: Text(l10n.settingsEmailSenderDisplayName),
          description: Text(widget.address),
          actions: [
            AxiButton.primary(
              widthBehavior: context.dialogSubmitWidth,
              loading:
                  _readStatus.isReading ||
                  (_submission != null && !recoveryRequired),
              onPressed: refreshAction
                  ? (_readStatus.isReading ? null : _refreshName)
                  : (canEdit ? _save : null),
              child: Text(refreshAction ? l10n.commonRefresh : l10n.commonSave),
            ),
          ],
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .stretch,
              spacing: context.spacing.s,
              children: [
                Text(
                  l10n.settingsEmailSenderDisplayNameDialogDescription,
                  style: context.textTheme.small,
                ),
                if (controller != null)
                  AxiTextFormField(
                    controller: controller,
                    variant: AxiInputVariant.outlined,
                    semanticsLabel: l10n.settingsEmailSenderDisplayName,
                    label: l10n.contactsDisplayNameLabel,
                    description: Text(
                      l10n.externalEmailSenderNameDefaultHint,
                      style: context.textTheme.supporting,
                    ),
                    keyboardType: TextInputType.name,
                    textInputAction: .done,
                    readOnly: !canEdit,
                    maxLines: 1,
                    validator: _validateName,
                    onSubmitted: (_) => _save(),
                    trailing: canEdit
                        ? ValueListenableBuilder<TextEditingValue>(
                            valueListenable: controller,
                            builder: (context, value, _) {
                              if (value.text.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return AxiIconButton.ghost(
                                iconData: LucideIcons.x,
                                buttonSize:
                                    EnvScope.maybeOf(
                                          context,
                                        )?.isDesktopPlatform ==
                                        true
                                    ? context.sizing.inputSuffixButtonSize
                                    : null,
                                semanticLabel: l10n.commonClear,
                                tooltip: l10n.commonClear,
                                onPressed: controller.clear,
                              );
                            },
                          )
                        : null,
                  ),
                if (_readStatus == _SenderNameReadStatus.reconciled)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      l10n.externalEmailSenderNameSaved(
                        _confirmedName ?? l10n.externalEmailSenderAddressOnly,
                      ),
                      style: context.textTheme.supporting,
                    ),
                  ),
                if (feedback != null)
                  Semantics(liveRegion: true, child: AxiErrorText(feedback)),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _EmailSetupColumns extends StatelessWidget {
  const _EmailSetupColumns({required this.children, required this.runSpacing});

  final List<Widget> children;
  final double runSpacing;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columnWidth = (constraints.maxWidth - spacing.m) / 2;
        final width = columnWidth >= context.sizing.profileWideSettingsMinWidth
            ? columnWidth
            : constraints.maxWidth;
        return Wrap(
          spacing: spacing.m,
          runSpacing: runSpacing,
          children: [
            for (final child in children) SizedBox(width: width, child: child),
          ],
        );
      },
    );
  }
}

class _EmailProviderInstructions extends StatelessWidget {
  const _EmailProviderInstructions({required this.provider});

  final ExternalEmailProvider provider;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: .stretch,
    spacing: context.spacing.xs,
    children: [
      AxiSelectionArea(
        child: Text(
          provider.instructions(context.l10n),
          style: context.textTheme.supporting,
        ),
      ),
      if (provider.helpUrl.isNotEmpty)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AxiLink(
            text: context.l10n.emailProviderHelpLink,
            link: provider.helpUrl,
            inline: true,
            confirmBeforeOpen: false,
          ),
        ),
    ],
  );
}

class _ExternalEmailAccountFieldLabel extends StatelessWidget {
  const _ExternalEmailAccountFieldLabel({
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: .stretch,
      spacing: context.spacing.xs,
      children: [
        Text(label, style: context.textTheme.fieldLabel),
        child,
      ],
    );
  }
}

class _EmailServerFields extends StatelessWidget {
  const _EmailServerFields({
    required this.title,
    required this.host,
    required this.port,
    required this.username,
    required this.security,
    required this.busy,
    required this.onSecurity,
  });
  final String title;
  final TextEditingController host;
  final TextEditingController port;
  final TextEditingController username;
  final EmailServerSecurity security;
  final bool busy;
  final ValueChanged<EmailServerSecurity> onSecurity;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: .stretch,
      spacing: context.spacing.m,
      children: [
        Text(title, style: context.textTheme.sectionTitle),
        _ExternalEmailAccountFieldLabel(
          label: l10n.emailServerHost,
          child: AxiTextFormField(
            controller: host,
            readOnly: busy,
            autocorrect: false,
            semanticsLabel: l10n.emailServerHost,
          ),
        ),
        _ExternalEmailAccountFieldLabel(
          label: l10n.emailServerPort,
          child: AxiTextFormField(
            controller: port,
            readOnly: busy,
            keyboardType: TextInputType.number,
            semanticsLabel: l10n.emailServerPort,
          ),
        ),
        _ExternalEmailAccountFieldLabel(
          label: l10n.linkedXmppEndpointSecurityLabel,
          child: AxiDropdown<EmailServerSecurity>(
            widthBehavior: AxiButtonWidth.expand,
            semanticLabel: l10n.linkedXmppEndpointSecurityLabel,
            buttonSize: AxiButtonSize.regular,
            value: security,
            options: [
              for (final mode in EmailServerSecurity.values)
                AxiDropdownOption(value: mode, label: mode.label),
            ],
            onChanged: busy ? null : onSecurity,
          ),
        ),
        _ExternalEmailAccountFieldLabel(
          label: l10n.emailServerUsername,
          child: AxiTextFormField(
            controller: username,
            readOnly: busy,
            autocorrect: false,
            semanticsLabel: l10n.emailServerUsername,
          ),
        ),
      ],
    );
  }
}

class _EmailProviderIcon extends StatelessWidget {
  const _EmailProviderIcon({required this.provider});

  final ExternalEmailProvider provider;

  @override
  Widget build(BuildContext context) {
    final brandIcon = switch (provider) {
      ExternalEmailProvider.gmail => FontAwesomeIcons.google,
      ExternalEmailProvider.microsoft => FontAwesomeIcons.microsoft,
      ExternalEmailProvider.yahoo => FontAwesomeIcons.yahoo,
      ExternalEmailProvider.yandex => FontAwesomeIcons.yandex,
      _ => null,
    };
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: context.sizing.iconButtonIconSize,
        child: Center(
          child: brandIcon == null
              ? Icon(
                  provider == ExternalEmailProvider.other
                      ? LucideIcons.server
                      : LucideIcons.mail,
                  size: context.sizing.menuItemIconSize,
                  color: context.colorScheme.mutedForeground,
                )
              : FaIcon(
                  brandIcon,
                  size: context.sizing.menuItemIconSize,
                  color: context.colorScheme.mutedForeground,
                ),
        ),
      ),
    );
  }
}
