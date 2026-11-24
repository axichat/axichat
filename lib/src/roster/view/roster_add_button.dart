// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/authentication/bloc/authentication_cubit.dart';
import 'package:axichat/src/app.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/roster/bloc/roster_cubit.dart';
import 'package:axichat/src/profile/bloc/profile_cubit.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class RosterAddButton extends StatelessWidget {
  const RosterAddButton({super.key});

  @override
  Widget build(BuildContext context) {
    final locate = context.read;
    final l10n = context.l10n;
    return AxiDialogFab(
      disabledReason: context.contactOfflineReason,
      tooltip: l10n.rosterAddTooltip,
      iconData: LucideIcons.userPlus,
      label: l10n.rosterAddLabel,
      dialogBuilder: (context) {
        String jid = '';
        String? title;
        return MultiBlocProvider(
          providers: [
            BlocProvider.value(value: locate<RosterCubit>()),
            BlocProvider.value(value: locate<AuthenticationCubit>()),
            BlocProvider.value(value: locate<ProfileCubit>()),
          ],
          child: StatefulBuilder(
            builder: (context, setState) {
              return AxiInputDialog(
                disabledReason: context.contactOfflineReason,
                title: Text(l10n.rosterAddTitle),
                callbackText: l10n.rosterAddLabel,
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const PrincipalAccountActionNotice(),
                    SizedBox(height: context.spacing.s),
                    BlocConsumer<RosterCubit, RosterState>(
                      listenWhen: (previous, current) =>
                          previous.actionState != current.actionState,
                      listener: (context, state) {
                        final actionState = state.actionState;
                        if (actionState is RosterActionSuccess &&
                            actionState.action == RosterActionType.add &&
                            actionState.jid == jid &&
                            context.canPop()) {
                          context.pop();
                        }
                      },
                      builder: (context, state) {
                        final actionState = state.actionState;
                        final errorMessage = switch (actionState) {
                          RosterActionFailure(
                            :final reason,
                            jid: final failedJid,
                          )
                              when actionState.action == RosterActionType.add &&
                                  failedJid == jid =>
                            _rosterFailureMessage(context, reason),
                          _ => null,
                        };
                        final isLoading = state.isRosterActionLoading(
                          RosterActionLoading(
                            action: RosterActionType.add,
                            jid: jid,
                          ),
                        );
                        return BlocSelector<
                          AuthenticationCubit,
                          AuthenticationState,
                          String
                        >(
                          selector: (authState) => authState.server,
                          builder: (context, server) {
                            return JidInput(
                              enabled: !isLoading,
                              error: errorMessage,
                              jidOptions: [
                                '${addressLocalPart(jid) ?? jid}@$server',
                              ],
                              onChanged: (value) {
                                setState(() => jid = value);
                              },
                            );
                          },
                        );
                      },
                    ),
                  ],
                ),
                loading: context.select<RosterCubit, bool>(
                  (cubit) => cubit.state.isRosterActionLoading(
                    RosterActionLoading(action: RosterActionType.add, jid: jid),
                  ),
                ),
                callback: jid.isEmpty
                    ? null
                    : () async {
                        if (normalizedBareAddressValue(
                              context.read<ProfileCubit>().state.jid,
                            ) ==
                            null) {
                          ShadToaster.maybeOf(context)?.show(
                            FeedbackToast.error(
                              message:
                                  context.l10n.conversationAccountUnavailable,
                            ),
                          );
                          return;
                        }
                        await context.read<RosterCubit>().addContact(
                          jid: jid,
                          title: title,
                        );
                      },
              );
            },
          ),
        );
      },
    );
  }
}

String _rosterFailureMessage(BuildContext context, RosterFailureReason reason) {
  final l10n = context.l10n;
  return switch (reason) {
    RosterFailureReason.invalidJid => l10n.jidInputInvalid,
    RosterFailureReason.addFailed ||
    RosterFailureReason.removeFailed ||
    RosterFailureReason.rejectFailed => l10n.authGenericError,
  };
}
