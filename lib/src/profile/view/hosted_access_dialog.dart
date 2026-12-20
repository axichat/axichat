// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/hosted_account/hosted_account_service.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Future<void> showHostedAccountAccessDialog(
  BuildContext context, {
  required String accountJid,
  String? title,
}) {
  final state = context.read<ProfileCubit>().state;
  if (state.jid != accountJid || !state.externalSendingDenied) {
    return Future<void>.value();
  }
  final dialog = BlocProvider.value(
    value: context.read<ProfileCubit>(),
    child: _HostedAccessDialog(accountJid: accountJid, title: title),
  );
  return showFadeScaleDialog<void>(context: context, builder: (_) => dialog);
}

class HostedAccountAccessButton extends StatelessWidget {
  const HostedAccountAccessButton({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProfileCubit, ProfileState>(
      builder: (context, state) {
        if (!state.externalSendingDenied) return const SizedBox.shrink();
        return AxiListButton(
          leading: Icon(
            LucideIcons.badgeCheck,
            size: context.sizing.menuItemIconSize,
          ),
          trailing: Icon(
            LucideIcons.chevronRight,
            size: context.sizing.menuItemIconSize,
          ),
          child: OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            spacing: context.spacing.m,
            overflowSpacing: context.spacing.xs,
            overflowAlignment: OverflowBarAlignment.start,
            children: [
              Text(context.l10n.settingsSendingAccess),
              Text(
                context.l10n.hostedAccessRestricted,
                style: context.textTheme.supporting,
              ),
            ],
          ),
          onPressed: () =>
              showHostedAccountAccessDialog(context, accountJid: state.jid),
        );
      },
    );
  }
}

class _HostedAccessDialog extends StatefulWidget {
  const _HostedAccessDialog({required this.accountJid, this.title});

  final String accountJid;
  final String? title;

  @override
  State<_HostedAccessDialog> createState() => _HostedAccessDialogState();
}

class _HostedAccessDialogState extends State<_HostedAccessDialog> {
  final _password = TextEditingController();
  final _xmppPassword = TextEditingController();

  Future<HostedRefreshFailure?>? _refreshing;
  bool _showPasswords = false;

  Future<void> _refresh() async {
    final operation = context.read<ProfileCubit>().refreshHostedAccess(
      password: _password.text.isEmpty ? null : _password.text,
      xmppPassword: _xmppPassword.text.isEmpty ? null : _xmppPassword.text,
    );
    setState(() {
      _refreshing = operation;
    });
    try {
      final failure = await operation;
      if (!mounted || !identical(_refreshing, operation)) return;
      if (failure == null) {
        _password.clear();
        _xmppPassword.clear();
        _showPasswords = false;
        return;
      }
      if (failure == HostedRefreshFailure.credentialsRequired ||
          failure == HostedRefreshFailure.authentication) {
        _showPasswords = true;
      }
      if (failure == HostedRefreshFailure.rateLimited) {
        context.showDisabledActionFeedback(
          reason: failure.resolve(context.l10n),
        );
      } else {
        ShadToaster.maybeOf(
          context,
        )?.show(FeedbackToast.error(message: failure.resolve(context.l10n)));
      }
    } finally {
      if (mounted && identical(_refreshing, operation)) {
        setState(() => _refreshing = null);
      }
    }
  }

  @override
  void dispose() {
    _password.clear();
    _xmppPassword.clear();
    _password.dispose();
    _xmppPassword.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final actionWidth = _showPasswords
        ? AxiButtonWidth.expand
        : AxiButtonWidth.fit;
    return BlocListener<ProfileCubit, ProfileState>(
      listenWhen: (previous, current) =>
          previous.jid != current.jid ||
          previous.externalSendingDenied != current.externalSendingDenied,
      listener: (context, state) {
        if (state.jid != widget.accountJid || !state.externalSendingDenied) {
          _password.clear();
          _xmppPassword.clear();
          if (ModalRoute.of(context)?.isCurrent == true) {
            Navigator.of(context).pop();
          }
        }
      },
      child: AxiDialog(
        mobileActionDirection: VerticalDirection.down,
        title: Text(widget.title ?? context.l10n.settingsSendingAccess),
        actions: [
          AxiButton.primary(
            widthBehavior: actionWidth,
            loading: _refreshing != null,
            onPressed: _refreshing == null ? _refresh : null,
            child: Text(context.l10n.hostedAccessRefresh),
          ),
          AxiButton.secondary(
            widthBehavior: actionWidth,
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.commonClose),
          ),
        ],
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          children: [
            Text(context.l10n.hostedAccessRestricted),
            if (_showPasswords) ...[
              SizedBox(height: context.spacing.m),
              PasswordInput(
                controller: _password,
                semanticsLabel: context.l10n.hostedAccessMailPassword,
                enabled: _refreshing == null,
              ),
              SizedBox(height: context.spacing.s),
              PasswordInput(
                controller: _xmppPassword,
                semanticsLabel: context.l10n.hostedAccessXmppPassword,
                enabled: _refreshing == null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
