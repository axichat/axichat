// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/common/email_validation.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/email/models/email_account.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum _ExternalEmailAccountsPageMode { list, form }

class ExternalEmailAccountsPage extends StatefulWidget {
  const ExternalEmailAccountsPage({super.key});

  @override
  State<ExternalEmailAccountsPage> createState() =>
      _ExternalEmailAccountsPageState();
}

class _ExternalEmailAccountsPageState extends State<ExternalEmailAccountsPage> {
  _ExternalEmailAccountsPageMode _mode = _ExternalEmailAccountsPageMode.list;
  String? _selectedAddress;

  void _showList() {
    setState(() {
      _mode = _ExternalEmailAccountsPageMode.list;
      _selectedAddress = null;
    });
  }

  void _showForm([String? address]) {
    setState(() {
      _mode = _ExternalEmailAccountsPageMode.form;
      _selectedAddress = address;
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthenticationCubit, AuthenticationState>(
      listenWhen: (previous, current) {
        final previousFailure = switch (previous) {
          AuthenticationComplete(:final externalEmailAccounts) =>
            externalEmailAccounts.failure,
          _ => null,
        };
        final currentFailure = switch (current) {
          AuthenticationComplete(:final externalEmailAccounts) =>
            externalEmailAccounts.failure,
          _ => null,
        };
        return currentFailure != null && currentFailure != previousFailure;
      },
      listener: (context, state) {
        final failure = switch (state) {
          AuthenticationComplete(:final externalEmailAccounts) =>
            externalEmailAccounts.failure,
          _ => null,
        };
        if (failure == null) return;
        ShadToaster.maybeOf(
          context,
        )?.show(FeedbackToast.error(message: failure.resolve(context.l10n)));
      },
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
        if (_mode == _ExternalEmailAccountsPageMode.list ||
            (selectedAddress != null && selectedAccount == null)) {
          return _ExternalEmailAccountList(
            management: management,
            onAdd: _showForm,
            onEdit: (account) => _showForm(account.address),
          );
        }
        return _ExternalEmailAccountForm(
          key: ValueKey<String?>(selectedAddress),
          account: selectedAccount,
          management: management,
          onCancel: _showList,
          onDone: _showList,
        );
      },
    );
  }
}

class _ExternalEmailAccountList extends StatelessWidget {
  const _ExternalEmailAccountList({
    required this.management,
    required this.onAdd,
    required this.onEdit,
  });

  final ExternalEmailAccountManagementState management;
  final VoidCallback onAdd;
  final ValueChanged<ExternalEmailAccountSummary> onEdit;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final sizing = context.sizing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: spacing.m,
      children: [
        Text(
          context.l10n.externalEmailAccountsTitle,
          style: context.textTheme.large,
        ),
        Text(
          context.l10n.externalEmailAccountsDescription,
          style: context.textTheme.small,
        ),
        AxiModalSurface(
          padding: EdgeInsets.all(spacing.m),
          backgroundColor: context.colorScheme.muted,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                LucideIcons.smartphone,
                size: sizing.menuItemIconSize,
                color: context.colorScheme.mutedForeground,
              ),
              SizedBox(width: spacing.s),
              Expanded(
                child: Text(
                  context.l10n.externalEmailAccountsDeviceNotice,
                  style: context.textTheme.small,
                ),
              ),
            ],
          ),
        ),
        if (management.accounts.accounts.isEmpty)
          Text(
            context.l10n.externalEmailAccountsEmpty,
            style: context.textTheme.muted,
            textAlign: TextAlign.center,
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: spacing.xs,
            children: [
              for (final account in management.accounts.accounts)
                AxiListButton(
                  leading: Icon(
                    LucideIcons.mail,
                    size: sizing.menuItemIconSize,
                  ),
                  onPressed:
                      management.action == ExternalEmailAccountAction.idle
                      ? () => onEdit(account)
                      : null,
                  child: OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    spacing: spacing.s,
                    overflowSpacing: spacing.xs,
                    overflowAlignment: OverflowBarAlignment.start,
                    children: [
                      Text(
                        account.address,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      _ExternalEmailAccountStatusChip(status: account.status),
                    ],
                  ),
                ),
            ],
          ),
        AxiButton.primary(
          leading: Icon(LucideIcons.plus, size: sizing.menuItemIconSize),
          widthBehavior: AxiButtonWidth.expand,
          onPressed: management.action == ExternalEmailAccountAction.idle
              ? onAdd
              : null,
          child: Text(context.l10n.externalEmailAccountAdd),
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
      label: switch (status) {
        ExternalEmailAccountStatus.connected =>
          context.l10n.externalEmailAccountStatusConnected,
        ExternalEmailAccountStatus.authenticationRequired =>
          context.l10n.externalEmailAccountStatusAuthenticationRequired,
      },
      tone: switch (status) {
        ExternalEmailAccountStatus.connected => AxiStatusChipTone.success,
        ExternalEmailAccountStatus.authenticationRequired =>
          AxiStatusChipTone.warning,
      },
    );
  }
}

class _ExternalEmailAccountForm extends StatefulWidget {
  const _ExternalEmailAccountForm({
    super.key,
    required this.account,
    required this.management,
    required this.onCancel,
    required this.onDone,
  });

  final ExternalEmailAccountSummary? account;
  final ExternalEmailAccountManagementState management;
  final VoidCallback onCancel;
  final VoidCallback onDone;

  @override
  State<_ExternalEmailAccountForm> createState() =>
      _ExternalEmailAccountFormState();
}

class _ExternalEmailAccountFormState extends State<_ExternalEmailAccountForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _addressController;
  final TextEditingController _passwordController = TextEditingController();
  Future<bool?>? _operation;
  bool _failed = false;

  bool get _busy =>
      _operation != null ||
      widget.management.action != ExternalEmailAccountAction.idle;

  @override
  void initState() {
    super.initState();
    _addressController = TextEditingController(text: widget.account?.address);
  }

  @override
  void dispose() {
    _addressController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? _validateAddress(String value) {
    final address = normalizedAddressValue(value);
    if (address == null || !address.isValidEmailAddress) {
      return context.l10n.externalEmailAccountInvalidAddress;
    }
    return null;
  }

  String? _validatePassword(String value) {
    if (value.trim().isEmpty) {
      return context.l10n.externalEmailAccountMissingPassword;
    }
    return null;
  }

  Future<void> _save() async {
    if (_busy || _formKey.currentState?.validateAndFocus() != true) {
      return;
    }
    final operation = widget.account == null
        ? context.read<AuthenticationCubit>().connectExternalEmailAccount(
            address: _addressController.text,
            appPassword: _passwordController.text,
          )
        : context
              .read<AuthenticationCubit>()
              .updateExternalEmailAccountPassword(
                address: widget.account!.address,
                appPassword: _passwordController.text,
              );
    setState(() {
      _operation = operation;
      _failed = false;
    });
    try {
      final success = await operation;
      if (!mounted) return;
      if (success) {
        widget.onDone();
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
      _failed = false;
    });
    try {
      final success = await operation;
      if (!mounted) return;
      if (success == true) {
        widget.onDone();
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
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: spacing.m,
        children: [
          Text(
            widget.account == null
                ? context.l10n.externalEmailAccountAdd
                : context.l10n.externalEmailAccountUpdatePassword,
            style: context.textTheme.large,
          ),
          Text(
            addressDomainPart(_addressController.text)?.toLowerCase() ==
                    'gmail.com'
                ? context.l10n.externalEmailAccountGmailAppPasswordDescription
                : context.l10n.externalEmailAccountAppPasswordDescription,
            style: context.textTheme.small,
          ),
          _ExternalEmailAccountFieldLabel(
            label: context.l10n.externalEmailAccountAddressLabel,
            child: AxiTextFormField(
              controller: _addressController,
              semanticsLabel: context.l10n.externalEmailAccountAddressLabel,
              autofocus: widget.account == null,
              readOnly: widget.account != null || _busy,
              autocorrect: false,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              validator: _validateAddress,
              onChanged: (_) => setState(() {}),
              autofillHints: const <String>[AutofillHints.username],
            ),
          ),
          _ExternalEmailAccountFieldLabel(
            label: context.l10n.externalEmailAccountAppPasswordLabel,
            child: PasswordInput(
              controller: _passwordController,
              semanticsLabel: context.l10n.externalEmailAccountAppPasswordLabel,
              placeholder: context.l10n.externalEmailAccountAppPasswordLabel,
              autofocus: widget.account != null,
              readOnly: _busy,
              textInputAction: TextInputAction.done,
              confirmValidator: _validatePassword,
              autofillHints: const <String>[AutofillHints.password],
              onSubmitted: _busy ? null : (_) => _save(),
            ),
          ),
          if (_failed)
            Semantics(
              liveRegion: true,
              child: Text(
                widget.management.failure?.resolve(context.l10n) ??
                    context.l10n.authGenericError,
                style: context.textTheme.small,
              ),
            ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: spacing.s,
            runSpacing: spacing.s,
            children: [
              AxiButton.outline(
                onPressed: _busy ? null : widget.onCancel,
                child: Text(context.l10n.commonCancel),
              ),
              AxiButton.primary(
                loading:
                    (action == ExternalEmailAccountAction.connecting ||
                        action ==
                            ExternalEmailAccountAction.updatingPassword) &&
                    actionAddress ==
                        normalizedAddressValue(_addressController.text),
                onPressed: _busy ? null : _save,
                child: Text(
                  widget.account == null
                      ? context.l10n.externalEmailAccountAdd
                      : context.l10n.externalEmailAccountUpdatePassword,
                ),
              ),
            ],
          ),
          if (widget.account case final account?) ...[
            ShadSeparator.horizontal(
              thickness: context.borderSide.width,
              color: context.borderSide.color,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: AxiButton.destructive(
                loading:
                    action == ExternalEmailAccountAction.removing &&
                    actionAddress == account.address,
                onPressed: _busy ? null : _remove,
                child: Text(context.l10n.commonRemove),
              ),
            ),
          ],
        ],
      ),
    );
  }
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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.spacing.xs,
      children: [
        Text(label, style: context.textTheme.small),
        child,
      ],
    );
  }
}
