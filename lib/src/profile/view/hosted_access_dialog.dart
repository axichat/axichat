// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/capability.dart';
import 'package:axichat/src/common/legal_urls.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/common/ui/buttons/axi_button_interaction.dart';
import 'package:axichat/src/hosted_account/hosted_account_service.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Future<void> showHostedAccountAccessDialog(
  BuildContext context, {
  required String accountJid,
  String? title,
}) {
  final locate = context.read;
  return showFadeScaleDialog<void>(
    context: context,
    builder: (_) => BlocProvider.value(
      value: locate<ProfileCubit>(),
      child: _HostedAccessDialog(accountJid: accountJid, title: title),
    ),
  );
}

class HostedAccountAccessButton extends StatelessWidget {
  const HostedAccountAccessButton({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProfileCubit, ProfileState>(
      builder: (context, state) => AxiListButton(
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
            Text(label ?? context.l10n.settingsCurrentPlan),
            if (state.currentPlanLabel(context.l10n) case final name?)
              Text(name, style: context.textTheme.supporting),
          ],
        ),
        onPressed: () => showHostedAccountAccessDialog(
          context,
          accountJid: state.jid,
          title: label,
        ),
      ),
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

  Future<void> _refresh() async {
    final restriction = await context.read<ProfileCubit>().refreshHostedAccess(
      password: _password.text.isEmpty ? null : _password.text,
      xmppPassword: _xmppPassword.text.isEmpty ? null : _xmppPassword.text,
    );
    if (!mounted || restriction == null) return;
    context.showDisabledActionFeedback(
      reason: restriction.resolve(context.l10n),
    );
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
    return BlocConsumer<ProfileCubit, ProfileState>(
      listenWhen: (previous, current) =>
          previous.jid != current.jid ||
          previous.hostedAccount.failure != current.hostedAccount.failure,
      listener: (context, state) {
        if (state.jid != widget.accountJid) {
          _password.clear();
          _xmppPassword.clear();
          Navigator.of(context).pop();
          return;
        }
        if (state.hostedAccount.failure case final failure?) {
          ShadToaster.maybeOf(
            context,
          )?.show(FeedbackToast.error(message: failure.resolve(context.l10n)));
        }
      },
      builder: (context, state) => AxiDialog(
        title: Text(widget.title ?? context.l10n.settingsCurrentPlan),
        description:
            state.usesHostedPolicy && !Capability.canOpenExternalAccountPages
            ? Text(context.l10n.settingsSubscriptionManagement)
            : null,
        actions: [
          if (Capability.canOpenHostedAccountPages(state.jid))
            AxiLink(
              text: context.l10n.accountWebsiteBillingAction,
              link: billingUrl,
              inline: true,
              confirmBeforeOpen: false,
            ),
          if (state.usesHostedPolicy)
            AxiButton.primary(
              loading: state.hostedAccount.refreshing,
              onPressed: state.hostedAccount.refreshing ? null : _refresh,
              child: Text(context.l10n.hostedAccessRefresh),
            ),
          AxiButton.secondary(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.commonClose),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state.currentPlanLabel(context.l10n) case final name?)
              Text(name),
            Text(state.hostedAccount.statusLabel(context.l10n)),
            if (state.hostedAccount.entitlement?.billingSynced == false) ...[
              SizedBox(height: context.spacing.s),
              Text(context.l10n.hostedAccessSyncPending),
            ],
            if (state.hostedAccount.failure ==
                    HostedRefreshFailure.credentialsRequired ||
                state.hostedAccount.failure ==
                    HostedRefreshFailure.authentication) ...[
              SizedBox(height: context.spacing.m),
              PasswordInput(
                controller: _password,
                semanticsLabel: context.l10n.hostedAccessMailPassword,
                enabled: !state.hostedAccount.refreshing,
              ),
              SizedBox(height: context.spacing.s),
              PasswordInput(
                controller: _xmppPassword,
                semanticsLabel: context.l10n.hostedAccessXmppPassword,
                enabled: !state.hostedAccount.refreshing,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
