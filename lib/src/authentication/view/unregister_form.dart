// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:axichat/src/settings/bloc/settings_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class UnregisterForm extends StatefulWidget {
  const UnregisterForm({super.key});

  static String title(AppLocalizations l10n) => l10n.authUnregisterTitle;

  @override
  State<UnregisterForm> createState() => _UnregisterFormState();
}

class _UnregisterFormState extends State<UnregisterForm> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _passwordTextController;

  @override
  void initState() {
    super.initState();
    _passwordTextController = TextEditingController();
  }

  @override
  void dispose() {
    _passwordTextController.dispose();
    super.dispose();
  }

  void _onPressed(BuildContext context) async {
    final form = _formKey.currentState;
    if (form == null || !form.validateAndFocus()) return;
    final passwordWasSkipped = context
        .read<AuthenticationCubit>()
        .passwordWasSkipped;
    final approved = await confirm(
      context,
      title: context.l10n.authUnregisterConfirmTitle,
      message: context.read<ProfileCubit>().state.usesHostedPolicy
          ? '${context.l10n.authUnregisterConfirmMessage}\n\n${context.l10n.hostedAccountDeletionSubscriptionNotice}'
          : context.l10n.authUnregisterConfirmMessage,
      confirmLabel: context.l10n.authUnregisterConfirmAction,
      cancelLabel: context.l10n.commonGoBack,
      destructiveConfirm: true,
    );
    if (!context.mounted || approved != true) return;
    await context.read<AuthenticationCubit>().unregister(
      username: context.read<ProfileCubit>().state.username,
      host: context.read<SettingsCubit>().state.endpointConfig.domain,
      password: passwordWasSkipped ? '' : _passwordTextController.value.text,
    );
    if (!context.mounted) return;
    _passwordTextController.clear();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthenticationCubit, AuthenticationState>(
      builder: (context, state) {
        final loading = state is AuthenticationUnregisterInProgress;
        final passwordWasSkipped = context.select<AuthenticationCubit, bool>(
          (cubit) => cubit.passwordWasSkipped,
        );
        final spacing = context.spacing;
        final unregisterErrorPadding = EdgeInsets.all(spacing.s);
        final unregisterFieldPadding = EdgeInsets.all(spacing.s);
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: context.designMode.isRefined
                  ? context.sizing.authFormMaxWidth
                  : double.infinity,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: context.designMode.isRefined
                    ? CrossAxisAlignment.stretch
                    : CrossAxisAlignment.center,
                children: [
                  Focus(
                    autofocus: true,
                    child: Semantics(
                      header: true,
                      child: Padding(
                        padding: context.designMode.isRefined
                            ? EdgeInsets.symmetric(horizontal: spacing.s)
                            : EdgeInsets.zero,
                        child: Text(
                          context.designMode.isRefined
                              ? context.l10n.profileDeleteAccount
                              : UnregisterForm.title(context.l10n),
                          style: context.designMode.isRefined
                              ? context.textTheme.authTitle
                              : context.textTheme.h3,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: spacing.l),
                  BlocSelector<ProfileCubit, ProfileState, bool>(
                    selector: (profile) => profile.usesHostedPolicy,
                    builder: (context, hosted) => hosted
                        ? Padding(
                            padding: EdgeInsets.all(context.spacing.s),
                            child: Text(
                              context
                                  .l10n
                                  .hostedAccountDeletionSubscriptionNotice,
                              style: context.textTheme.supporting,
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  if (context.designMode.isRefined) ...[
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: spacing.s),
                      child: Text(
                        context.l10n.authUnregisterConfirmMessage,
                        style: context.textTheme.supporting,
                      ),
                    ),
                    SizedBox(height: spacing.m),
                  ],
                  if (passwordWasSkipped)
                    Padding(
                      padding: unregisterFieldPadding,
                      child: Text(
                        context.l10n.authDeviceOnlyPasswordManagedDeleteHint,
                        textAlign: context.designMode.isRefined
                            ? TextAlign.start
                            : TextAlign.center,
                        style: context.designMode.isRefined
                            ? context.textTheme.supporting
                            : context.textTheme.small,
                      ),
                    ),
                  if (state is AuthenticationUnregisterFailure)
                    Padding(
                      padding: unregisterErrorPadding,
                      child: Text(
                        state.message.resolve(context.l10n),
                        textAlign: context.designMode.isRefined
                            ? TextAlign.start
                            : TextAlign.center,
                        style: context.textTheme.small.copyWith(
                          color: context.colorScheme.destructive,
                        ),
                      ),
                    ),
                  if (!passwordWasSkipped)
                    Padding(
                      padding: unregisterFieldPadding,
                      child: PasswordInput(
                        maxLength: null,
                        placeholder: context.l10n.authPasswordPlaceholder,
                        readOnly: loading,
                        controller: _passwordTextController,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _onPressed(context),
                        autofillHints: const [AutofillHints.password],
                      ),
                    ),
                  SizedBox(
                    height: context.designMode.isRefined
                        ? spacing.l
                        : spacing.s,
                  ),
                  Padding(
                    padding: context.designMode.isRefined
                        ? EdgeInsets.symmetric(horizontal: spacing.s)
                        : EdgeInsets.zero,
                    child: AxiButton.destructive(
                      widthBehavior: context.designMode.isRefined
                          ? AxiButtonWidth.expand
                          : AxiButtonWidth.fit,
                      loading: loading,
                      onPressed: loading ? null : () => _onPressed(context),
                      child: Text(context.l10n.profileDeleteAccount),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
