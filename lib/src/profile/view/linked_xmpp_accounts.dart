// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/common/ui/history_import_sheet.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/linked_xmpp_accounts_cubit.dart';
import 'package:axichat/src/storage/database.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:axichat/src/xmpp/linked/linked_xmpp_account_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum _LinkedXmppAccountsPageMode { list, form }

class LinkedXmppAccountsPage extends StatefulWidget {
  const LinkedXmppAccountsPage({super.key, this.pageBuilder});

  final Widget Function(String title, Widget body)? pageBuilder;

  @override
  State<LinkedXmppAccountsPage> createState() => _LinkedXmppAccountsPageState();
}

class _LinkedXmppAccountsPageState extends State<LinkedXmppAccountsPage> {
  _LinkedXmppAccountsPageMode _mode = _LinkedXmppAccountsPageMode.list;
  String? _selectedAccountJid;

  void _showList() {
    setState(() {
      _mode = _LinkedXmppAccountsPageMode.list;
      _selectedAccountJid = null;
    });
  }

  void _showAdd() {
    setState(() {
      _mode = _LinkedXmppAccountsPageMode.form;
      _selectedAccountJid = null;
    });
  }

  void _showEdit(LinkedXmppAccount account) {
    setState(() {
      _mode = _LinkedXmppAccountsPageMode.form;
      _selectedAccountJid = account.accountJid;
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<LinkedXmppAccountsCubit, LinkedXmppAccountsState>(
      listenWhen: (previous, current) =>
          (previous.failure != current.failure && current.failure != null) ||
          (previous.warning != current.warning && current.warning != null),
      listener: (context, state) {
        final toaster = ShadToaster.maybeOf(context);
        final failure = state.failure;
        if (failure != null) {
          if (_mode == _LinkedXmppAccountsPageMode.list) {
            toaster?.show(
              FeedbackToast.error(message: failure.label(context.l10n)),
            );
          }
          return;
        }
        final warning = state.warning;
        if (warning != null) {
          toaster?.show(
            FeedbackToast.warning(message: warning.label(context.l10n)),
          );
        }
      },
      builder: (context, state) {
        final selectedAccountJid = _selectedAccountJid;
        final selectedAccount = selectedAccountJid == null
            ? null
            : state.accounts
                  .where((account) => account.accountJid == selectedAccountJid)
                  .firstOrNull;
        if (_mode == _LinkedXmppAccountsPageMode.list ||
            (selectedAccountJid != null && selectedAccount == null)) {
          final list = Padding(
            padding: EdgeInsets.symmetric(horizontal: context.spacing.m),
            child: _LinkedXmppAccountList(
              showTitle: widget.pageBuilder == null,
              state: state,
              onAdd: _showAdd,
              onEdit: _showEdit,
            ),
          );
          return widget.pageBuilder?.call(
                context.l10n.linkedXmppAccountsTitle,
                list,
              ) ??
              list;
        }
        final title = selectedAccount == null
            ? context.l10n.linkedXmppAddAccount
            : context.l10n.linkedXmppEditAccount;
        final form = _LinkedXmppAccountForm(
          showTitle: widget.pageBuilder == null,
          key: ValueKey<String>(selectedAccountJid ?? 'new'),
          account: selectedAccount,
          status: selectedAccountJid == null
              ? null
              : state.statuses[selectedAccountJid],
          state: state,
          onDone: _showList,
          onCancel: _showList,
        );
        return widget.pageBuilder?.call(title, form) ?? form;
      },
    );
  }
}

class _LinkedXmppAccountList extends StatelessWidget {
  final bool showTitle;
  const _LinkedXmppAccountList({
    required this.showTitle,
    required this.state,
    required this.onAdd,
    required this.onEdit,
  });

  final LinkedXmppAccountsState state;
  final VoidCallback onAdd;
  final ValueChanged<LinkedXmppAccount> onEdit;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: spacing.m,
      children: [
        if (showTitle)
          Text(
            context.l10n.linkedXmppAccountsTitle,
            style: context.designMode.isRefined
                ? context.textTheme.pageTitle
                : context.textTheme.large,
          ),
        if (state.accounts.isEmpty)
          AxiSelectionArea(
            child: Text(
              context.l10n.linkedXmppAccountsDescription,
              style: context.textTheme.supporting,
            ),
          ),
        if (state.hasCredentialStorageFailure)
          AxiModalSurface(
            padding: EdgeInsets.all(spacing.m),
            backgroundColor: context.colorScheme.muted,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  LucideIcons.triangleAlert,
                  size: sizing.menuItemIconSize,
                  color: context.colorScheme.destructive,
                ),
                SizedBox(width: spacing.s),
                Expanded(
                  child: Text(
                    context.l10n.linkedXmppCredentialStorageError,
                    style: context.textTheme.small,
                  ),
                ),
              ],
            ),
          ),
        if (state.accounts.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: spacing.xs,
            children: [
              for (final account in state.accounts)
                AxiListButton(
                  leading: context.designMode.isRefined
                      ? AccountAxiAvatar(
                          accountJid: account.accountJid,
                          size: sizing.iconButtonSize,
                        )
                      : Icon(
                          LucideIcons.messageSquareMore,
                          size: sizing.menuItemIconSize,
                        ),
                  trailing: context.designMode.isRefined
                      ? Icon(
                          LucideIcons.chevronRight,
                          size: sizing.menuItemIconSize,
                          color: context.colorScheme.mutedForeground,
                        )
                      : null,
                  onPressed: state.busy ? null : () => onEdit(account),
                  child: context.designMode.isRefined
                      ? Padding(
                          padding: EdgeInsets.symmetric(vertical: spacing.s),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: spacing.xs,
                            children: [
                              Text(
                                account.accountJid,
                                style: context.textTheme.accountLabel,
                              ),
                              _LinkedXmppStatusChip(
                                status: state.statuses[account.accountJid],
                              ),
                            ],
                          ),
                        )
                      : OverflowBar(
                          alignment: MainAxisAlignment.spaceBetween,
                          spacing: spacing.s,
                          overflowSpacing: spacing.xs,
                          overflowAlignment: OverflowBarAlignment.start,
                          children: [
                            Text(account.accountJid),
                            _LinkedXmppStatusChip(
                              status: state.statuses[account.accountJid],
                            ),
                          ],
                        ),
                ),
            ],
          ),
        AxiButton.primary(
          leading: Icon(LucideIcons.plus, size: sizing.menuItemIconSize),
          widthBehavior: AxiButtonWidth.expand,
          onPressed: state.busy ? null : onAdd,
          child: Text(context.l10n.linkedXmppAddAccount),
        ),
        AxiSelectionArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: spacing.xs,
            children: [
              Text(
                context.l10n.linkedXmppAccountsDeviceNotice,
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

class _LinkedXmppStatusChip extends StatelessWidget {
  const _LinkedXmppStatusChip({required this.status});

  final LinkedXmppAccountStatus? status;

  @override
  Widget build(BuildContext context) {
    if (context.designMode.isRefined &&
        (status == LinkedXmppAccountStatus.connecting ||
            status == LinkedXmppAccountStatus.syncing)) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: context.sizing.menuItemIconSize,
            child: AxiProgressIndicator(color: context.colorScheme.info),
          ),
          SizedBox(width: context.spacing.s),
          Flexible(
            child: AxiStatusChip(
              label: status!.label(context.l10n),
              tone: AxiStatusChipTone.info,
              maxLines: null,
            ),
          ),
        ],
      );
    }
    return AxiStatusChip(
      label: status?.label(context.l10n) ?? context.l10n.commonUnknownLabel,
      tone: status?.tone ?? AxiStatusChipTone.neutral,
      maxLines: context.designMode.isRefined ? null : 1,
    );
  }
}

class _LinkedXmppAccountForm extends StatefulWidget {
  final bool showTitle;
  const _LinkedXmppAccountForm({
    required this.showTitle,
    super.key,
    required this.account,
    required this.status,
    required this.state,
    required this.onDone,
    required this.onCancel,
  });

  final LinkedXmppAccount? account;
  final LinkedXmppAccountStatus? status;
  final LinkedXmppAccountsState state;
  final VoidCallback onDone;
  final VoidCallback onCancel;

  @override
  State<_LinkedXmppAccountForm> createState() => _LinkedXmppAccountFormState();
}

class _LinkedXmppAccountFormState extends State<_LinkedXmppAccountForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _jidController;
  final FocusNode _jidFocusNode = FocusNode();
  late final TextEditingController _passwordController;
  late final TextEditingController _hostController;
  late final TextEditingController _portController;
  late bool _initialRememberPassword;
  late bool _rememberPassword;
  late bool _showAdvanced;
  LinkedXmppAccountFailure? _failure;
  late LinkedXmppEndpointSecurity _endpointSecurity;

  bool get _creatingAccount =>
      widget.account == null ||
      !sameBareAddress(widget.account!.accountJid, _jidController.text);

  bool get _canCorrectAddress =>
      widget.account?.authenticatedAt == null || _creatingAccount;

  bool get _requiresPassword =>
      _creatingAccount ||
      widget.status == LinkedXmppAccountStatus.needsPassword;

  String get _operationAccountJid => _jidController.text.trim();

  bool get _rememberPasswordChanged =>
      _rememberPassword != _initialRememberPassword;

  @override
  void initState() {
    super.initState();
    _jidController = TextEditingController(text: widget.account?.accountJid);
    _passwordController = TextEditingController();
    _hostController = TextEditingController(text: widget.account?.hostOverride);
    _portController = TextEditingController(
      text: widget.account?.portOverride?.toString(),
    );
    _initialRememberPassword =
        widget.state.passwordPersistenceAvailable &&
        (widget.account == null ||
            widget.state.passwordPersistences[widget.account!.accountJid] ==
                LinkedXmppPasswordPersistence.remembered);
    _rememberPassword = _initialRememberPassword;
    _showAdvanced = widget.account?.hostOverride != null;
    _endpointSecurity =
        widget.account?.endpointSecurity ?? LinkedXmppEndpointSecurity.startTls;
  }

  @override
  void didUpdateWidget(covariant _LinkedXmppAccountForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state.busy) {
      _failure = null;
    } else if (widget.state.failure != oldWidget.state.failure ||
        widget.state.failedOperation != oldWidget.state.failedOperation) {
      _failure = widget.state.failure;
    }
    final account = widget.account;
    if (!widget.state.passwordPersistenceAvailable) {
      _initialRememberPassword = false;
      _rememberPassword = false;
      return;
    }
    if (account == null || _rememberPasswordChanged) return;
    final previousPersistence =
        oldWidget.state.passwordPersistences[account.accountJid];
    final persistence = widget.state.passwordPersistences[account.accountJid];
    if (persistence != previousPersistence) {
      _initialRememberPassword =
          persistence == LinkedXmppPasswordPersistence.remembered;
      _rememberPassword = _initialRememberPassword;
    }
  }

  @override
  void dispose() {
    _cancelPendingSave?.call();
    _jidController.dispose();
    _jidFocusNode.dispose();
    _passwordController.dispose();
    _hostController.dispose();
    _portController.dispose();
    super.dispose();
  }

  String? _validateJid(String value) {
    final accountJid = validatedAccountAddress(value);
    final localPart = addressLocalPart(accountJid);
    final domainPart = addressDomainPart(accountJid);
    if (accountJid == null ||
        localPart == null ||
        localPart.isEmpty ||
        domainPart == null ||
        domainPart.isEmpty) {
      return context.l10n.jidInputInvalid;
    }
    if (_creatingAccount && isAxiImAccountAddress(accountJid)) {
      return context.l10n.linkedAxiImAccountError;
    }
    if (sameBareAddress(accountJid, widget.state.principalJid)) {
      return context.l10n.linkedXmppPrincipalAccountError;
    }
    return null;
  }

  String? _validatePassword(String value) {
    if (_requiresPassword && value.isEmpty) {
      return context.l10n.authPasswordRequired;
    }
    return null;
  }

  String? _validatePort(String value) {
    final host = _hostController.text.trim();
    final port = value.trim();
    if (host.isEmpty != port.isEmpty) {
      return context.l10n.linkedXmppServerFieldsError;
    }
    if (port.isEmpty) return null;
    final parsedPort = int.tryParse(port);
    if (parsedPort == null || parsedPort < 1 || parsedPort > 65535) {
      return context.l10n.linkedXmppPortError;
    }
    return null;
  }

  VoidCallback? _cancelPendingSave;

  Future<void> _save() async {
    if (_cancelPendingSave != null ||
        _formKey.currentState?.validateAndFocus() != true) {
      return;
    }
    final hostOverride = _hostController.text.trim().isEmpty
        ? null
        : _hostController.text.trim();
    final portOverride = _portController.text.trim().isEmpty
        ? null
        : int.parse(_portController.text.trim());
    _cancelPendingSave = context.read<LinkedXmppAccountsCubit>().cancelSave;
    try {
      final success = _creatingAccount
          ? await context.read<LinkedXmppAccountsCubit>().addAccount(
              correctingAccountJid: widget.account?.accountJid,
              accountJid: _operationAccountJid,
              password: _passwordController.text,
              rememberPassword: _rememberPassword,
              hostOverride: hostOverride,
              portOverride: portOverride,
              endpointSecurity: hostOverride == null ? null : _endpointSecurity,
            )
          : await context.read<LinkedXmppAccountsCubit>().updateAccount(
              accountJid: widget.account!.accountJid,
              password: _passwordController.text.isEmpty
                  ? null
                  : _passwordController.text,
              rememberPassword:
                  _passwordController.text.isNotEmpty ||
                      _rememberPasswordChanged
                  ? _rememberPassword
                  : null,
              hostOverride: hostOverride,
              portOverride: portOverride,
              endpointSecurity: hostOverride == null ? null : _endpointSecurity,
            );
      if (success && mounted) {
        widget.onDone();
      }
    } finally {
      _cancelPendingSave = null;
    }
  }

  Future<void> _setEnabled(bool enabled) async {
    final account = widget.account;
    if (account == null) return;
    await context.read<LinkedXmppAccountsCubit>().setEnabled(
      accountJid: account.accountJid,
      enabled: enabled,
    );
  }

  void _loadOlderConversations() {
    final account = widget.account;
    if (account == null) return;
    showHistoryImport(
      context,
      source: HistorySource(MessageTransport.xmpp, account.accountJid),
    );
  }

  Future<void> _remove() async {
    final account = widget.account;
    if (account == null) return;
    final confirmed = await confirm(
      context,
      title: context.l10n.linkedXmppRemoveTitle,
      message: context.l10n.linkedXmppRemoveMessage(account.accountJid),
      confirmLabel: context.l10n.commonRemove,
    );
    if (confirmed != true || !mounted) return;
    final success = await context.read<LinkedXmppAccountsCubit>().removeAccount(
      account.accountJid,
    );
    if (success && mounted) {
      widget.onDone();
    }
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    final linkedAccountDomains = [
      for (final domain in xmppAddressDomainHints)
        if (domain != EndpointConfig.axiImDomain) domain,
    ];
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: spacing.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: spacing.m,
              children: [
                if (widget.showTitle)
                  Text(
                    widget.account == null
                        ? context.l10n.linkedXmppAddAccount
                        : context.l10n.linkedXmppEditAccount,
                    style: context.designMode.isRefined
                        ? context.textTheme.pageTitle
                        : context.textTheme.large,
                  ),
                _LinkedXmppFieldLabel(
                  label: context.l10n.linkedXmppAccountJidLabel,
                  child: context.designMode.isRefined
                      ? AddressAutocompleteField(
                          variant: AxiInputVariant.outlined,
                          controller: _jidController,
                          focusNode: _jidFocusNode,
                          semanticsLabel:
                              context.l10n.linkedXmppAccountJidLabel,
                          readOnly: !_canCorrectAddress || widget.state.busy,
                          textInputAction: TextInputAction.next,
                          onSubmitted: (_) =>
                              FocusScope.of(context).nextFocus(),
                          onChanged: (_) => setState(() {}),
                          validator: _validateJid,
                          autofillHints: const [AutofillHints.username],
                          requireEmailAddress: false,
                          knownAddresses: const [],
                          suggestionDomains: linkedAccountDomains.toSet(),
                          preferredDomains: linkedAccountDomains,
                        )
                      : AxiTextFormField(
                          variant: context.designMode.isRefined
                              ? AxiInputVariant.outlined
                              : AxiInputVariant.ghost,
                          controller: _jidController,
                          focusNode: _jidFocusNode,
                          semanticsLabel:
                              context.l10n.linkedXmppAccountJidLabel,
                          autofocus: false,
                          readOnly: !_canCorrectAddress || widget.state.busy,
                          autocorrect: false,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          onChanged: (_) => setState(() {}),
                          validator: _validateJid,
                          autofillHints: const <String>[AutofillHints.username],
                        ),
                ),
                if (_canCorrectAddress && widget.account != null)
                  Text(
                    context.l10n.historyCorrectAccountAddress,
                    style: context.textTheme.muted,
                  ),
                _LinkedXmppFieldLabel(
                  label: context.l10n.authPassword,
                  child: PasswordInput(
                    showLabel: !context.designMode.isRefined,
                    controller: _passwordController,
                    autofocus: false,
                    enabled: true,
                    readOnly: widget.state.busy,
                    textInputAction: TextInputAction.done,
                    semanticsLabel: context.l10n.authPassword,
                    placeholder: _requiresPassword
                        ? context.l10n.authPassword
                        : context.l10n.linkedXmppPasswordOptionalHint,
                    confirmValidator: _validatePassword,
                    autofillHints: const <String>[AutofillHints.password],
                    onSubmitted: widget.state.busy ? null : (_) => _save(),
                  ),
                ),
                AxiCheckboxFormField(
                  key: ValueKey<bool>(_rememberPassword),
                  initialValue: _rememberPassword,
                  enabled: widget.state.passwordPersistenceAvailable,
                  busy: widget.state.busy,
                  inputLabel: Text(
                    context.l10n.linkedXmppRememberPasswordLabel,
                  ),
                  inputSublabel: Text(
                    widget.state.passwordPersistenceAvailable
                        ? context.l10n.linkedXmppRememberPasswordDescription
                        : context.l10n.linkedXmppSessionOnlyPasswordDescription,
                  ),
                  onChanged: (value) {
                    setState(() {
                      _rememberPassword = value;
                    });
                  },
                ),
                if (context.designMode.isRefined)
                  AxiDisclosureButton(
                    label: context.l10n.linkedXmppAdvancedOptions,
                    expanded: _showAdvanced,
                    onPressed: widget.state.busy
                        ? null
                        : () => setState(() => _showAdvanced = !_showAdvanced),
                  )
                else
                  Align(
                    alignment: AlignmentDirectional.center,
                    widthFactor: 1,
                    child: AxiButton.ghost(
                      widthBehavior: AxiButtonWidth.expand,
                      leading: Icon(
                        _showAdvanced
                            ? LucideIcons.chevronUp
                            : LucideIcons.chevronDown,
                        size: sizing.menuItemIconSize,
                      ),
                      onPressed: widget.state.busy
                          ? null
                          : () {
                              setState(() {
                                _showAdvanced = !_showAdvanced;
                              });
                            },
                      child: Text(context.l10n.linkedXmppAdvancedOptions),
                    ),
                  ),
                if (_showAdvanced) ...[
                  Text(
                    context.l10n.linkedXmppDiscoveryDescription,
                    style: context.textTheme.muted,
                  ),
                  _LinkedXmppFieldLabel(
                    label: context.l10n.linkedXmppHostPlaceholder,
                    child: AxiTextFormField(
                      variant: context.designMode.isRefined
                          ? AxiInputVariant.outlined
                          : AxiInputVariant.ghost,
                      controller: _hostController,
                      semanticsLabel: context.l10n.linkedXmppHostPlaceholder,
                      readOnly: widget.state.busy,
                      autocorrect: false,
                      textInputAction: TextInputAction.next,
                    ),
                  ),
                  _LinkedXmppFieldLabel(
                    label: context.l10n.authEndpointPortPlaceholder,
                    child: AxiTextFormField(
                      variant: context.designMode.isRefined
                          ? AxiInputVariant.outlined
                          : AxiInputVariant.ghost,
                      controller: _portController,
                      semanticsLabel: context.l10n.authEndpointPortPlaceholder,
                      readOnly: widget.state.busy,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      validator: _validatePort,
                      onSubmitted: widget.state.busy ? null : (_) => _save(),
                    ),
                  ),
                  _LinkedXmppFieldLabel(
                    label: context.l10n.linkedXmppEndpointSecurityLabel,
                    child: AxiDropdown<LinkedXmppEndpointSecurity>(
                      buttonSize: context.designMode.isRefined
                          ? AxiButtonSize.regular
                          : AxiButtonSize.sm,
                      semanticLabel:
                          context.l10n.linkedXmppEndpointSecurityLabel,
                      enabled: !widget.state.busy,
                      value: _endpointSecurity,
                      widthBehavior: AxiButtonWidth.expand,
                      selectedBuilder: (context, value) => Text(
                        value.label(context.l10n),
                        style: context.designMode.isRefined
                            ? context.textTheme.fieldInput
                            : context.textTheme.small,
                      ),
                      options: LinkedXmppEndpointSecurity.values
                          .map(
                            (security) =>
                                AxiDropdownOption<LinkedXmppEndpointSecurity>(
                                  value: security,
                                  label: security.label(context.l10n),
                                  child: Text(security.label(context.l10n)),
                                ),
                          )
                          .toList(growable: false),
                      onChanged: (value) {
                        setState(() {
                          _endpointSecurity = value;
                        });
                      },
                    ),
                  ),
                ],
                if (_failure case final failure?
                    when widget.state.failedOperation !=
                        LinkedXmppAccountOperation.changingEnabled)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      failure.label(context.l10n),
                      style: context.designMode.isRefined
                          ? context.textTheme.error
                          : context.textTheme.small,
                    ),
                  ),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: spacing.s,
                  runSpacing: spacing.s,
                  children: [
                    AxiButton.primary(
                      widthBehavior: AxiButtonWidth.expand,
                      loading: widget.state.operationIsFor(
                        LinkedXmppAccountOperation.saving,
                        _operationAccountJid,
                      ),
                      onPressed: widget.state.busy ? null : _save,
                      child: Text(
                        _creatingAccount
                            ? context.l10n.commonConnect
                            : context.l10n.commonSave,
                      ),
                    ),
                    AxiButton.outline(
                      onPressed: widget.state.busy ? null : widget.onCancel,
                      child: Text(context.l10n.commonCancel),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (widget.account case final account?) ...[
            SizedBox(height: spacing.m),
            ShadSeparator.horizontal(
              thickness: context.borderSide.width,
              color: context.borderSide.color,
            ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: spacing.m,
                vertical: spacing.s,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: spacing.s,
                children: [
                  if (widget.state.olderConversationsExhausted(
                    account.accountJid,
                  ))
                    Text(
                      context.l10n.linkedXmppOlderConversationsExhausted,
                      style: context.textTheme.supporting,
                    )
                  else
                    AxiListButton(
                      leading: Icon(
                        LucideIcons.history,
                        size: sizing.menuItemIconSize,
                      ),
                      trailing: Icon(
                        LucideIcons.chevronRight,
                        size: sizing.menuItemIconSize,
                      ),
                      onPressed: widget.state.busy
                          ? null
                          : _loadOlderConversations,
                      child: Text(context.l10n.historyImportTitle),
                    ),
                ],
              ),
            ),
            ShadSeparator.horizontal(
              thickness: context.borderSide.width,
              color: context.borderSide.color,
            ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: spacing.m,
                vertical: spacing.s,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: spacing.xs,
                children: [
                  OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    overflowAlignment: OverflowBarAlignment.start,
                    spacing: spacing.s,
                    overflowSpacing: spacing.s,
                    children: [
                      _LinkedXmppEnableControl(
                        enabled: account.enabled,
                        pending: widget.state.operationIsFor(
                          LinkedXmppAccountOperation.changingEnabled,
                          account.accountJid,
                        ),
                        onChanged: widget.state.busy ? null : _setEnabled,
                      ),
                      AxiButton.destructive(
                        loading: widget.state.operationIsFor(
                          LinkedXmppAccountOperation.removing,
                          account.accountJid,
                        ),
                        onPressed: widget.state.busy ? null : _remove,
                        child: Text(context.l10n.commonRemove),
                      ),
                    ],
                  ),
                  _LinkedXmppStatusChip(status: widget.status),
                  if (_failure case final error?
                      when widget.state.failedOperation ==
                          LinkedXmppAccountOperation.changingEnabled)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        error.label(context.l10n),
                        style: context.textTheme.error,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LinkedXmppEnableControl extends StatelessWidget {
  const _LinkedXmppEnableControl({
    required this.enabled,
    required this.pending,
    required this.onChanged,
  });

  final bool enabled;
  final bool pending;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: context.spacing.s,
      children: [
        Text(
          context.l10n.linkedXmppEnableAccount,
          style: context.textTheme.body,
        ),
        AxiSwitch(
          value: enabled,
          onChanged: onChanged,
          enabled: onChanged != null,
        ),
        SizedBox.square(
          dimension: context.sizing.menuItemIconSize,
          child: pending
              ? Semantics(
                  label: context.l10n.accessibilityLoadingLabel,
                  child: const AxiProgressIndicator(),
                )
              : null,
        ),
      ],
    ),
  );
}

class _LinkedXmppFieldLabel extends StatelessWidget {
  const _LinkedXmppFieldLabel({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.spacing.xs,
      children: [
        Text(
          label,
          style: context.designMode.isRefined
              ? context.textTheme.fieldLabel
              : context.textTheme.small,
        ),
        child,
      ],
    );
  }
}

extension LinkedXmppAccountStatusPresentation on LinkedXmppAccountStatus {
  String label(AppLocalizations l10n) => switch (this) {
    LinkedXmppAccountStatus.disabled => l10n.linkedXmppStatusDisabled,
    LinkedXmppAccountStatus.paused => l10n.linkedXmppStatusPaused,
    LinkedXmppAccountStatus.needsPassword => l10n.linkedXmppStatusNeedsPassword,
    LinkedXmppAccountStatus.connecting =>
      l10n.sessionCapabilityStatusConnecting,
    LinkedXmppAccountStatus.syncing => l10n.sessionCapabilityStatusSyncing,
    LinkedXmppAccountStatus.connected => l10n.sessionCapabilityStatusConnected,
    LinkedXmppAccountStatus.encryptionUnavailable =>
      l10n.linkedXmppStatusEncryptionUnavailable,
    LinkedXmppAccountStatus.error => l10n.linkedXmppStatusConnectionFailed,
  };

  AxiStatusChipTone get tone => switch (this) {
    LinkedXmppAccountStatus.connected => AxiStatusChipTone.success,
    LinkedXmppAccountStatus.connecting ||
    LinkedXmppAccountStatus.syncing => AxiStatusChipTone.info,
    LinkedXmppAccountStatus.needsPassword ||
    LinkedXmppAccountStatus.encryptionUnavailable => AxiStatusChipTone.warning,
    LinkedXmppAccountStatus.error => AxiStatusChipTone.error,
    LinkedXmppAccountStatus.disabled ||
    LinkedXmppAccountStatus.paused => AxiStatusChipTone.neutral,
  };
}

extension on LinkedXmppEndpointSecurity {
  String label(AppLocalizations l10n) => switch (this) {
    LinkedXmppEndpointSecurity.startTls => l10n.linkedXmppStartTlsLabel,
    LinkedXmppEndpointSecurity.directTls => l10n.linkedXmppDirectTlsLabel,
  };
}

extension on LinkedXmppAccountFailure {
  String label(AppLocalizations l10n) => switch (this) {
    LinkedXmppAccountFailure.invalidAccountJid => l10n.jidInputInvalid,
    LinkedXmppAccountFailure.principalAccountCannotBeLinked =>
      l10n.linkedXmppPrincipalAccountError,
    LinkedXmppAccountFailure.axiImAccountCannotBeLinked =>
      l10n.linkedAxiImAccountError,
    LinkedXmppAccountFailure.passwordRequired => l10n.authPasswordRequired,
    LinkedXmppAccountFailure.invalidEndpoint =>
      l10n.linkedXmppServerFieldsError,
    LinkedXmppAccountFailure.credentialStorage =>
      l10n.linkedXmppCredentialStorageError,
    LinkedXmppAccountFailure.mamUnsupported =>
      l10n.linkedXmppMamUnsupportedError,
    LinkedXmppAccountFailure.authentication =>
      l10n.linkedXmppCredentialsRejected,
    LinkedXmppAccountFailure.timeout => l10n.emailSetupTimeout,
    LinkedXmppAccountFailure.certificate => l10n.emailSetupCertificateError,
    LinkedXmppAccountFailure.connection => l10n.authConnectionUnavailable,
    LinkedXmppAccountFailure.archive => l10n.xmppOperationMamGlobalFailure,
    LinkedXmppAccountFailure.invalidPrincipalJid ||
    LinkedXmppAccountFailure.accountAlreadyLinked ||
    LinkedXmppAccountFailure.accountNotFound => l10n.authGenericError,
  };
}

extension on LinkedXmppAccountWarning {
  String label(AppLocalizations l10n) => switch (this) {
    LinkedXmppAccountWarning.remoteDeviceRetirement =>
      l10n.linkedXmppRemoveDeviceWarning,
  };
}
